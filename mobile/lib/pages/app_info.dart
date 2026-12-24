import 'package:flutter/material.dart';

import '../data/updates.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'impostazioni_page.dart' show SettingsCard, SettingsRow;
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
    final available = store?.available;
    final status = switch (store) {
      null => '',
      _ when store.checking => 'controllo se c’è una versione nuova…',
      _ when store.problem != null => store.problem!,
      _ when available != null => 'è uscita la ${available.version}',
      _ when store.checkedAt != null => 'hai l’ultima versione',
      _ => '',
    };
    return SettingsCard(
      title: 'App',
      children: [
        if (store != null)
          SettingsRow(
            glyph: available == null ? CnsGlyph.retry : CnsGlyph.download,
            title: available == null ? 'Controlla gli aggiornamenti' : 'Scarica la ${available.version}',
            detail: status.isEmpty ? 'CNS $version' : 'CNS $version · $status',
            onTap: available != null
                ? () => downloadUpdate(context, available)
                : store.checking
                ? null
                : store.check,
          ),
        SettingsRow(
          glyph: CnsGlyph.eye,
          title: 'Privacy',
          detail: 'Quali dati usa CNS',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyPage())),
        ),
        Text(
          '${store == null && version.isNotEmpty ? 'CNS $version. ' : ''}Uscite, copertine e foto da Deezer; uscite annunciate da iTunes.',
          style: CnsText.small.copyWith(height: 1.5),
        ),
      ],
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
      'Più volte al giorno un programma su GitHub controlla su Deezer e iTunes gli artisti che segui. Nel registro pubblico scrive solo numeri.',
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
