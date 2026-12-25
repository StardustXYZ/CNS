import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/ascolto.dart';
import '../data/discografia.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import 'account_pages.dart' show attempt;
import 'list_pages.dart' show ArtistsScope;
import 'widgets.dart';

/// Write only the changed paths, including when a song completes the release.
Future<bool> saveBookmark(BuildContext context, SavedArtist artist, Fatte marks, {Canzoni? songs, Notes? later}) async {
  final store = ArtistsScope.of(context);
  final fields = <String, dynamic>{'fatte': marks, 'canzoni': ?songs, 'ascoltare': ?later};
  if (artist.lista == Lists.recuperando && artist.autoSposta) {
    final groups = groupReleases(DiscographyScope.of(context).entry(artist.id).releases, artist.nome);
    if (queueOf(groups, marks, artist.tipiRecupero).finished &&
        !queueOf(groups, artist.fatte, artist.tipiRecupero).finished) {
      fields['lista'] = Lists.controllare;
    }
  }
  final ok = await attempt(context, () => store.updateProgress(artist, fields));
  if (ok && fields.containsKey('lista') && context.mounted) {
    say(context, 'Discografia finita: ${artist.nome} è passato in Controllare.');
  }
  return ok;
}

Future<void> showFinished(BuildContext context, String artistId) => showCnsSheet<void>(context, (sheet) {
  final store = ArtistsScope.of(sheet);
  final a = store.byId(artistId);
  final groups = groupReleases(DiscographyScope.of(sheet).entry(artistId).releases, a?.nome ?? '');
  final q = a == null ? null : queueOf(groups, a.fatte, a.tipiRecupero);
  if (a == null || a.lista != Lists.recuperando || a.fineTenuta || q == null || !q.finished) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (sheet.mounted && ModalRoute.of(sheet)?.isCurrent == true) Navigator.pop(sheet);
    });
    return const SizedBox.shrink();
  }
  void choose(String list) {
    Navigator.pop(sheet);
    attempt(
      context,
      () =>
          store.update(a.id, {'fine_tenuta': list == Lists.recuperando, if (list != Lists.recuperando) 'lista': list}),
    );
  }

  final result = q.skippedCount > 0
      ? 'Ascoltate ${q.listenedCount}, saltate ${q.skippedCount}.'
      : q.total == 1
      ? 'Hai ascoltato l’unica uscita scelta.'
      : 'Hai ascoltato tutte e ${q.total} le uscite scelte.';
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      Row(
        spacing: 12,
        children: [
          ArtistPhoto(url: a.foto, name: a.nome, size: 56),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Discografia finita', style: CnsText.pill.copyWith(color: CnsColors.accent)),
                Text(a.nome, style: CnsText.heavyDialog),
              ],
            ),
          ),
        ],
      ),
      const BookmarkBar(value: 1),
      Text('$result Cosa ne facciamo?', style: CnsText.body.copyWith(height: 1.5)),
      CnsButton('Sposta in Controllare', onPressed: () => choose(Lists.controllare)),
      const Text('Ti avviso quando esce qualcosa di nuovo.', style: CnsText.finePrint),
      ActionPair(
        CnsButton('Tieni qui', tone: ButtonTone.secondary, onPressed: () => choose(Lists.recuperando)),
        CnsButton('Archivia', tone: ButtonTone.secondary, onPressed: () => choose(Lists.archivio)),
      ),
    ],
  );
});
