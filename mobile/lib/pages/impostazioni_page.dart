import 'dart:async';

import 'package:flutter/material.dart';

import '../data/account.dart' show AccountStore, ReauthNeeded;
import '../data/backup.dart';
import '../data/copia.dart' show BackupError, ParsedBackup;
import '../data/notifications.dart';
import '../data/release_labels.dart';
import '../theme.dart';
import '../widgets/artwork.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import 'account_pages.dart';
import 'app_info.dart';

/// Gives the pages the notifications of this phone (null without Firebase, as in some tests).
class NotificationScope extends InheritedNotifier<NotificationStore> {
  const NotificationScope({super.key, required NotificationStore? store, required super.child})
    : super(notifier: store);

  static NotificationStore? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NotificationScope>()?.notifier;
}

/// Gives the Impostazioni page the backup ("Salva la copia", "Ripristina").
class BackupScope extends InheritedWidget {
  const BackupScope({super.key, required this.service, required super.child});

  final BackupService service;

  static BackupService of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BackupScope>()!.service;

  @override
  bool updateShouldNotify(BackupScope oldWidget) => service != oldWidget.service;
}

/// The version of the app shown in Impostazioni (read at start from the APK; "" in the tests).
String appVersion = '';

/// Impostazioni: the account, the notifications on this phone, the backup copy and the app.
class ImpostazioniPage extends StatelessWidget {
  const ImpostazioniPage({super.key});

  @override
  Widget build(BuildContext context) {
    return TabBody(
      index: 3,
      banner: const UpdateBanner(),
      children: [
        const AccountCard(),
        const NotificationsCard(),
        const BackupCard(),
        AppInfoCard(version: appVersion),
      ],
    );
  }
}

/// Una sezione di Impostazioni: titoletto e riquadro.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Eyebrow(title),
        CnsCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children),
        ),
      ],
    ),
  );
}

/// Una riga di Impostazioni che apre o avvia qualcosa.
class SettingsRow extends StatelessWidget {
  const SettingsRow({super.key, required this.glyph, required this.title, required this.detail, required this.onTap});
  final CnsGlyph glyph;
  final String title, detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            spacing: 12,
            children: [
              CnsIcon(glyph, size: 20, color: CnsColors.textMuted),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: CnsText.choice),
                    Text(detail, style: CnsText.caption),
                  ],
                ),
              ),
              const CnsIcon(CnsGlyph.next, color: CnsColors.faint),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Account": who is signed in, the user code and the way out.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final account = AccountScope.of(context);
    final user = account.user;
    if (user == null) return const SizedBox();
    final name = user.name ?? '';
    final how = user.google ? 'Google' : 'email e password';
    return SettingsCard(
      title: 'Account',
      children: [
        Row(
          spacing: 12,
          children: [
            ArtistPhoto(url: '', name: name.isEmpty ? user.email : name, size: 52),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name.isEmpty ? user.email : name, style: CnsText.artist),
                  Text(name.isEmpty ? 'Accesso con $how' : '${user.email} · $how', style: CnsText.label),
                ],
              ),
            ),
          ],
        ),
        UserCode(uid: user.uid, boxed: true),
        ActionPair(
          CnsButton(
            'Esci',
            tone: ButtonTone.secondary,
            compact: true,
            onPressed: account.busy ? null : () => confirmSignOut(context, account),
          ),
          CnsButton(
            'Elimina l’account',
            tone: ButtonTone.remove,
            compact: true,
            onPressed: account.busy ? null : () => confirmDeleteAccount(context, account),
          ),
        ),
      ],
    );
  }
}

/// "Copia di sicurezza": a file with the lists, notes, bookmarks, alerts and the Novità, in the
/// same format as the web app (a copy made on one is restored on the other).
class BackupCard extends StatefulWidget {
  const BackupCard({super.key});

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _busy = false;
  String? _message;
  bool _ok = true;

  /// Runs "Salva" or "Ripristina" and shows how it went.
  Future<void> _run(Future<String?> Function(BackupService service) action) async {
    final service = BackupScope.of(context);
    try {
      final message = await action(service);
      if (mounted && message != null) setState(() => _show(message, ok: true));
    } on BackupError catch (err) {
      if (mounted) setState(() => _show('Copia non ripristinata: ${err.message}.', ok: false));
    } catch (err) {
      if (mounted) setState(() => _show('$err', ok: false));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The bar under the buttons, only while the phone works (not while a window asks something).
  Future<T> _working<T>(Future<T> Function() work) async {
    setState(() => _busy = true);
    try {
      return await work();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message, {required bool ok}) {
    _message = message;
    _ok = ok;
  }

  Future<String?> _save(BackupService service) async {
    final count = await _working(service.save);
    return count == null ? null : 'Copia salvata: ${_artists(count)} ✓';
  }

  Future<String?> _restore(BackupService service) async {
    final backup = await service.choose();
    if (backup == null || !mounted) return null;
    if (!await _confirm(backup)) return null;
    // Without connection Firestore keeps the copy and answers only when it is sent
    final slow = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _show('Sei senza connessione: si salva da solo quando torna la rete.', ok: true));
    });
    try {
      await _working(() => service.restore(backup));
    } finally {
      slow.cancel();
    }
    final n = backup.artists.length;
    return '${n == 1 ? 'Ripristinato' : 'Ripristinati'} ${_artists(n)} ✓';
  }

  static String _artists(int n) => n == 1 ? '1 artista' : '$n artisti';

  Future<bool> _confirm(ParsedBackup backup) async {
    final n = backup.artists.length;
    final skipped = switch (backup.skipped) {
      0 => '',
      1 => ' Uno non è valido e lo salto.',
      final s => ' $s non sono validi e li salto.',
    };
    return confirmAction(
      context,
      title: 'Ripristinare la copia?',
      message:
          'Ripristino ${_artists(n)} dalla copia${backupDay(backup.saved, DateTime.now())}.$skipped '
          'Quelli con lo stesso codice vengono sostituiti, gli altri restano.',
      confirm: 'Ripristina',
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = BackupScope.of(context);
    return SettingsCard(
      title: 'Copia di sicurezza',
      children: [
        const Text(
          'Un file con liste, note, segnalibri, canzoni spuntate e avvisi. Vale anche per l’app web.',
          style: CnsText.paragraph,
        ),
        ActionPair(
          ListenableBuilder(
            listenable: service.changes,
            builder: (context, _) => CnsButton(
              'Salva la copia',
              compact: true,
              onPressed: _busy || !service.ready ? null : () => _run(_save),
            ),
          ),
          CnsButton(
            'Ripristina',
            tone: ButtonTone.secondary,
            compact: true,
            onPressed: _busy ? null : () => _run(_restore),
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: Text(_message!, style: CnsText.problem.copyWith(color: _ok ? CnsColors.accent : CnsColors.red)),
          ),
      ],
    );
  }
}

/// "Notifiche": the switch for this phone.
class NotificationsCard extends StatelessWidget {
  const NotificationsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = NotificationScope.of(context);
    return SettingsCard(
      title: 'Notifiche',
      children: store == null
          ? const [Text('Le notifiche non sono disponibili in questa versione dell’app.', style: CnsText.detail)]
          : [
              CnsSwitch(
                'Notifiche su questo telefono',
                detail: store.on
                    ? 'Tocca una notifica per aprire Novità.'
                    : 'Accendile per sapere qui delle uscite nuove.',
                value: store.on,
                onChanged: store.ready && !store.busy ? store.setOn : null,
              ),
              if (store.on)
                for (final (alert, title, detail) in const [
                  (
                    Alert.weekly,
                    'Riepilogo del venerdì',
                    'Le uscite della settimana e quelle in arrivo, in una notifica sola.',
                  ),
                  (
                    Alert.others,
                    'Canzoni sui dischi di altri',
                    'Quando un artista di Controllare canta sul disco di un altro. Può arrivare fino a due settimane dopo.',
                  ),
                ])
                  CnsSwitch(
                    title,
                    detail: detail,
                    value: store.alerts?.contains(alert) ?? false,
                    onChanged: store.alerts == null ? null : (on) => store.setAlert(alert, on),
                  ),
              if (store.loading || store.busy) const LinearProgressIndicator(minHeight: 2),
              if (store.problem != null)
                Semantics(
                  liveRegion: true,
                  child: Text(store.problem!, style: CnsText.problem.copyWith(color: CnsColors.yellow)),
                ),
              Text(
                'Di notte, dalle 23 alle 8, arrivano senza suono.',
                style: CnsText.paragraph.copyWith(color: CnsColors.textMuted),
              ),
            ],
    );
  }
}

/// "Elimina l'account", after asking: the data in Firebase and the account go away for good.
Future<void> confirmDeleteAccount(BuildContext context, AccountStore account) async {
  final ok = await confirmAction(
    context,
    title: 'Eliminare l’account?',
    glyph: CnsGlyph.remove,
    message:
        'Cancello da Firebase i tuoi artisti con note e segnalibri, le Novità, le uscite in arrivo, '
        'i telefoni per le notifiche e l’account, anche per l’app web.',
    warning: 'Non si può annullare: prima, se vuoi, salva la copia di sicurezza.',
    confirm: 'Elimina',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  var deleted = false;
  Future<void> delete() async {
    try {
      await account.deleteAccount();
    } on ReauthNeeded catch (need) {
      // Firebase wants a recent sign-in: Google's window, or the password, then again.
      // Nothing is deleted before this confirmation
      String? password;
      if (!need.google) {
        if (!context.mounted) return;
        password = await _askPassword(context, account.user?.email ?? '');
        if (password == null) return; // closed: nothing deleted
      }
      await account.reauthenticate(password: password);
      await account.deleteAccount();
    }
    deleted = true;
  }

  if (await attempt(context, delete) && deleted) {
    messenger.showSnackBar(const SnackBar(content: Text('Account eliminato.')));
  }
}

/// The password again, before deleting an e-mail account (null if the window is closed).
Future<String?> _askPassword(BuildContext context, String email) => showDialog<String>(
  context: context,
  animationStyle: motionStyle(context),
  builder: (_) => _PasswordDialog(email: email),
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.email});

  final String email;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CnsDialog(
      title: 'Conferma chi sei',
      glyph: CnsGlyph.lock,
      danger: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Per sicurezza scrivi di nuovo la password di ${widget.email}. Se chiudi questa finestra non cancello niente.',
          ),
          const SizedBox(height: 12),
          CnsField(
            label: 'Password',
            controller: _field,
            obscure: true,
            autofocus: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (v) => Navigator.of(context).pop(v),
          ),
        ],
      ),
      confirm: 'Conferma ed elimina',
      onConfirm: () => Navigator.of(context).pop(_field.text),
    );
  }
}
