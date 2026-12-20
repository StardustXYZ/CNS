import 'package:flutter/material.dart';

import '../data/updates.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'impostazioni_page.dart' show SettingsCard;
import 'widgets.dart' show openLink;

/// Gives the pages the update check (null in the tests).
class UpdateScope extends InheritedNotifier<UpdateStore> {
  const UpdateScope({super.key, required UpdateStore? store, required super.child}) : super(notifier: store);

  static UpdateStore? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}

/// Opens the APK in the browser, which downloads it; then the person opens the file to install.
Future<void> downloadUpdate(BuildContext context, AppRelease release) async {
  await openLink(context, release.apkUrl);
  if (!context.mounted) return;
  say(
    context,
    'Quando il download finisce, apri il file e tocca Aggiorna. Se Android lo chiede, permetti '
    'l’installazione dal browser. I tuoi artisti restano nell’account.',
  );
}

/// The notice at the top of the app when a newer version is out.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final store = UpdateScope.of(context);
    if (store == null || !store.showNotice) return const SizedBox();
    final release = store.available!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: CnsCard(
        border: CnsColors.accent.withAlpha(0x66),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 12,
              children: [
                const Vinyl(size: 40),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('È uscita la versione ${release.version} di CNS', style: CnsText.button),
                      const Text('I tuoi artisti restano nell’account.', style: CnsText.caption),
                    ],
                  ),
                ),
              ],
            ),
            ActionPair(
              CnsButton('Non ora', compact: true, tone: ButtonTone.secondary, onPressed: store.dismiss),
              CnsButton(
                'Scarica',
                compact: true,
                glyph: CnsGlyph.download,
                onPressed: () => downloadUpdate(context, release),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// At the bottom of Impostazioni: the version, the check for a new one, and the privacy note.
class AppInfoCard extends StatelessWidget {
  const AppInfoCard({super.key, required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    final store = UpdateScope.of(context);
    String status;
    if (store == null) {
      status = '';
    } else if (store.checking) {
      status = 'Controllo se c’è una versione nuova…';
    } else if (store.problem != null) {
      status = store.problem!;
    } else if (store.available != null) {
      status = 'È uscita la versione ${store.available!.version}.';
    } else if (store.checkedAt != null) {
      status = 'Hai l’ultima versione.';
    } else {
      status = '';
    }
    return SettingsCard(
      title: 'App',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('CNS, versione $version.'),
          const Text(
            'Uscite, copertine e foto da Deezer; uscite annunciate da iTunes.',
            style: TextStyle(fontSize: 12, color: CnsColors.textMuted),
          ),
          if (status.isNotEmpty) Text(status),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (store != null && store.available != null)
                FilledButton.icon(
                  onPressed: () => downloadUpdate(context, store.available!),
                  icon: const Icon(Icons.download),
                  label: Text('Scarica la ${store.available!.version}'),
                )
              else if (store != null)
                OutlinedButton.icon(
                  onPressed: store.checking ? null : store.check,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Controlla gli aggiornamenti'),
                ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyPage())),
                icon: const Icon(Icons.privacy_tip_outlined),
                label: const Text('Privacy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The public pages the stores ask for (published with the web app on GitHub Pages).
const privacyUrl = 'https://stardustxyz.github.io/CNS/privacy.html';
const deleteAccountUrl = 'https://stardustxyz.github.io/CNS/elimina-account.html';

/// "Privacy": what CNS keeps, where, who sees it, and how to delete it. In plain words.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static const sections = [
    (
      'Cosa salva CNS',
      'Su Firebase (Google): la tua email e il nome se entri con Google, gli artisti con liste, note, segnalibro e canzoni spuntate, i tipi di avviso, le Novità e le uscite in arrivo, l’argomento ntfy e un codice per ogni telefono con le notifiche.',
    ),
    ('Sul telefono', 'Una copia delle discografie scaricate da Deezer e la data in cui hai guardato le Novità.'),
    (
      'Chi vede i tuoi dati',
      'Nell’app nessun altro. Chi gestisce CNS ha accesso alla console di Firebase: non guarda i dati, non li condivide e non li usa per altro.',
    ),
    (
      'Controllo e notifiche',
      'Ogni tre ore un programma su GitHub controlla su Deezer e iTunes gli artisti che segui. Nel registro pubblico scrive solo numeri.',
    ),
    (
      'Cosa non fa',
      'Niente pubblicità, statistiche o tracciamento. Uscite, copertine e foto da Deezer; uscite annunciate da iTunes.',
    ),
    (
      'Cancellare i dati',
      'Impostazioni → Elimina l’account. Se resta qualcosa, il controllo lo cancella entro poche ore.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const CnsAppBar('Privacy'),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final (title, text) in sections) ...[
                Semantics(header: true, child: Text(title, style: CnsText.section)),
                const SizedBox(height: 4),
                Text(text, style: CnsText.paragraph),
                const SizedBox(height: 18),
              ],
              const SizedBox(height: 4),
              CnsButton(
                'Informativa sul web',
                tone: ButtonTone.secondary,
                glyph: CnsGlyph.external,
                onPressed: () => openLink(context, privacyUrl),
              ),
              const SizedBox(height: 8),
              CnsButton(
                'Elimina l’account dal web',
                tone: ButtonTone.secondary,
                glyph: CnsGlyph.external,
                onPressed: () => openLink(context, deleteAccountUrl),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
