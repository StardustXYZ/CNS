import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/account.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'app_info.dart' show PrivacyPage;

class AccountScope extends InheritedNotifier<AccountStore> {
  const AccountScope({super.key, required AccountStore store, required super.child}) : super(notifier: store);

  static AccountStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AccountScope>()!.notifier!;
}

Future<bool> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on AccountError catch (err) {
    if (context.mounted) say(context, err.message);
  } catch (err) {
    if (context.mounted) say(context, 'Qualcosa non ha funzionato: $err');
  }
  return false;
}

Future<void> confirmSignOut(BuildContext context, AccountStore account) async {
  final ok = await confirmAction(
    context,
    title: 'Uscire dall’account?',
    message: 'I tuoi artisti restano salvati nell’account: li ritrovi quando rientri.',
    confirm: 'Esci',
  );
  if (ok && context.mounted) await attempt(context, account.signOut);
}

class AccessGate extends StatelessWidget {
  const AccessGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final account = AccountScope.of(context);
    final user = account.user;
    if (user != null && user.verified && account.admission == Admission.admitted) return child;
    if (user == null) return _Welcome(account);
    if (!user.verified) return _ConfirmEmail(account, user);

    final refused = account.admission == Admission.notAdmitted;
    final failed = refused || account.admission == Admission.error;
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            StatusSliver(
              child: PageStatus(
                vinyl: failed ? const Vinyl(size: 112, label: CnsColors.redBorder) : const Vinyl(spinning: true),
                title: failed ? 'Non riesco a controllare l’accesso' : 'Controllo l’accesso…',
                detail: refused
                    ? 'Firebase non fa entrare questo account (${user.email}). Esci e rientra; se succede ancora, scrivi a chi gestisce CNS.'
                    : failed
                    ? 'Controlla la connessione e riprova.'
                    : user.email,
                actions: [
                  if (failed)
                    CnsButton(
                      'Riprova',
                      glyph: CnsGlyph.retry,
                      onPressed: account.busy ? null : account.checkAdmission,
                    ),
                  CnsButton(
                    'Esci dall’account',
                    tone: ButtonTone.link,
                    onPressed: account.busy ? null : () => confirmSignOut(context, account),
                  ),
                  UserCode(uid: user.uid),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Il centro occupa lo spazio rimasto sopra le azioni. Se manca spazio scorre tutto.
class _AccessLayout extends StatelessWidget {
  const _AccessLayout({required this.content, required this.actions, this.bottom = 34});
  final Widget content;
  final double bottom;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Center(
                          child: Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: content),
                        ),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: actions),
                      SizedBox(height: bottom),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome(this.account);
  final AccountStore account;

  @override
  Widget build(BuildContext context) => _AccessLayout(
    bottom: 10,
    content: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Vinyl.logo(),
          SizedBox(height: 18),
          Text('Chi Ni Sindimu', textAlign: TextAlign.center, style: CnsText.welcome),
          SizedBox(height: 10),
          Text(
            'Le uscite nuove degli artisti che segui e le discografie da recuperare, dall’inizio.',
            textAlign: TextAlign.center,
            style: CnsText.intro,
          ),
        ],
      ),
    ),
    actions: [
      if (account.available) ...[
        CnsButton(
          'Accedi con Google',
          tone: ButtonTone.paper,
          onPressed: account.busy ? null : () => attempt(context, account.signInWithGoogle),
        ),
        CnsButton(
          'Accedi con email e password',
          glyph: CnsGlyph.mail,
          tone: ButtonTone.secondary,
          onPressed: account.busy
              ? null
              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => EmailLoginPage(account: account))),
        ),
      ] else
        Text(
          'L’accesso non è disponibile in questa versione dell’app.',
          textAlign: TextAlign.center,
          style: CnsText.subtitle.copyWith(color: CnsColors.yellow),
        ),
      Semantics(
        link: true,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyPage())),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              alignment: WrapAlignment.center,
              children: [
                Text('Ognuno vede solo i suoi artisti. ', style: CnsText.caption.copyWith(color: CnsColors.faint)),
                Text(
                  'Privacy',
                  style: CnsText.caption.copyWith(
                    color: CnsColors.accent,
                    decoration: TextDecoration.underline,
                    decorationColor: CnsColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _ConfirmEmail extends StatelessWidget {
  const _ConfirmEmail(this.account, this.user);
  final AccountStore account;
  final AccountUser user;

  @override
  Widget build(BuildContext context) => _AccessLayout(
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 18,
      children: [
        Container(
          width: 72,
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: CnsColors.accent.withValues(alpha: .14), shape: BoxShape.circle),
          child: const CnsIcon(CnsGlyph.mail, size: 34, color: CnsColors.accent),
        ),
        const Text('Conferma la tua email', style: CnsText.confirmation),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Ti ho mandato un link a '),
              TextSpan(text: user.email, style: CnsText.body),
              const TextSpan(text: '. Aprilo (guarda anche nello spam), poi torna qui.'),
            ],
          ),
          style: CnsText.intro,
        ),
      ],
    ),
    actions: [
      CnsButton(
        'Ho confermato',
        onPressed: account.busy
            ? null
            : () => attempt(context, () async {
                if (!await account.reloadVerified() && context.mounted) {
                  say(context, 'L’email non risulta ancora confermata.');
                }
              }),
      ),
      CnsButton(
        'Rimanda l’email',
        tone: ButtonTone.secondary,
        onPressed: account.busy
            ? null
            : () => attempt(context, () async {
                await account.sendVerification();
                if (context.mounted) say(context, 'Email di conferma mandata di nuovo.');
              }),
      ),
      CnsButton('Esci', tone: ButtonTone.link, onPressed: account.busy ? null : () => confirmSignOut(context, account)),
      UserCode(uid: user.uid),
    ],
  );
}

class UserCode extends StatelessWidget {
  const UserCode({super.key, required this.uid, this.boxed = false});
  final String uid;
  final bool boxed; // in Impostazioni: riquadro con il codice accorciato, si copia intero

  @override
  Widget build(BuildContext context) => boxed
      ? Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            color: CnsColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CnsColors.border),
          ),
          child: _row(context),
        )
      : _row(context);

  Widget _row(BuildContext context) => Row(
    children: [
      if (boxed)
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'Codice utente  ',
              children: [
                TextSpan(
                  text: uid.length > 9 ? '${uid.substring(0, 4)}…${uid.substring(uid.length - 4)}' : uid,
                  style: const TextStyle(fontFamily: 'monospace', color: CnsColors.text),
                ),
              ],
            ),
            style: CnsText.caption,
          ),
        )
      else
        Expanded(child: Text('Codice utente: $uid', style: CnsText.caption)),
      IconButton(
        tooltip: 'Copia il codice utente',
        icon: const CnsIcon(CnsGlyph.copy, color: CnsColors.accent),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: uid));
          if (context.mounted) say(context, 'Codice utente copiato.');
        },
      ),
    ],
  );
}

class EmailLoginPage extends StatefulWidget {
  const EmailLoginPage({super.key, required this.account});
  final AccountStore account;

  @override
  State<EmailLoginPage> createState() => _EmailLoginPageState();
}

enum _Invalid { email, password }

class _EmailLoginPageState extends State<EmailLoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _hidden = true;
  String? _problem;
  _Invalid? _invalid;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _report(String? text, [_Invalid? field]) => setState(() {
    _problem = text;
    _invalid = field;
  });

  Future<void> _submit() async {
    if (widget.account.busy) return;
    final email = _email.text.trim(), password = _password.text;
    if (!looksLikeEmail(email)) return _report('Scrivi un indirizzo email valido.', _Invalid.email);
    if (password.length < 6) return _report('La password deve avere almeno 6 caratteri.', _Invalid.password);
    _report(null);
    FocusScope.of(context).unfocus();
    try {
      await (_register ? widget.account.register(email, password) : widget.account.signInWithEmail(email, password));
      if (mounted && ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
    } on AccountError catch (err) {
      if (mounted) _report(err.message);
    } catch (err) {
      if (mounted) _report('Qualcosa non ha funzionato: $err');
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (!looksLikeEmail(email)) {
      _report('Scrivi prima la tua email, poi tocca di nuovo «Password dimenticata?».', _Invalid.email);
      return;
    }
    _report(null);
    FocusScope.of(context).unfocus();
    final ok = await attempt(context, () => widget.account.sendPasswordReset(email));
    if (ok && mounted) say(context, 'Ti ho mandato un’email per scegliere una nuova password.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.account,
    builder: (context, _) {
      final busy = widget.account.busy;
      return Scaffold(
        appBar: const CnsAppBar('Accedi con email'),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: AutofillGroup(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 17, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CnsSegments<bool>(
                        labels: const {false: 'Ho già un account', true: 'Sono nuovo'},
                        value: _register,
                        onChanged: busy
                            ? null
                            : (value) => setState(() {
                                _register = value;
                                _invalid = null;
                                _problem = null;
                              }),
                      ),
                      const SizedBox(height: 13),
                      CnsField(
                        label: 'Email',
                        controller: _email,
                        enabled: !busy,
                        hint: _register ? null : 'nome@esempio.it',
                        invalid: _invalid == _Invalid.email,
                        onChanged: _problem == null ? null : (_) => _report(null),
                        keyboardType: TextInputType.emailAddress,
                        action: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                      ),
                      const SizedBox(height: 16),
                      CnsField(
                        label: 'Password',
                        controller: _password,
                        enabled: !busy,
                        obscure: _hidden,
                        invalid: _invalid == _Invalid.password,
                        onChanged: _problem == null ? null : (_) => _report(null),
                        autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        helper: _register ? 'Almeno 6 caratteri' : null,
                        suffix: IconButton(
                          tooltip: _hidden ? 'Mostra la password' : 'Nascondi la password',
                          icon: CnsIcon(_hidden ? CnsGlyph.eye : CnsGlyph.hidden, size: 20, color: CnsColors.textMuted),
                          onPressed: () => setState(() => _hidden = !_hidden),
                        ),
                      ),
                      if (_problem != null) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Row(
                            spacing: 8,
                            children: [
                              const CnsIcon(CnsGlyph.warning, color: CnsColors.red),
                              Expanded(child: Text(_problem!, style: CnsText.problem)),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      CnsButton(
                        busy ? 'Un momento…' : (_register ? 'Crea l’account' : 'Accedi'),
                        onPressed: busy ? null : _submit,
                      ),
                      const SizedBox(height: 16),
                      if (_register)
                        const Text(
                          'Ti arriva un’email di conferma: l’account vale solo dopo aver aperto il suo link.',
                          style: CnsText.finePrint,
                        )
                      else
                        CnsButton('Password dimenticata?', tone: ButtonTone.link, onPressed: busy ? null : _reset),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
