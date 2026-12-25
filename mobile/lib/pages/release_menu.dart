import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/ascolto.dart';
import '../data/discografia.dart';
import '../data/release_labels.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import 'bookmark.dart';
import 'list_pages.dart' show ArtistsScope;
import 'listen_later.dart';
import 'widgets.dart';

String? _voteLabel(SavedArtist a, String key) {
  final (vote, note) = voteOf(a, key);
  final label = [if (vote > 0) '$vote su $maxVote', if (note.isNotEmpty) note].join(' · ');
  return label.isEmpty ? null : label;
}

enum _Choice { listen, upTo, undo, later, vote, spotify, deezer, hide }

Future<void> releaseMenu(BuildContext context, SavedArtist artist, ReleaseGroup group, {int Function()? now}) async {
  final store = ArtistsScope.of(context);
  final discos = DiscographyScope.of(context);
  final r = group.main;
  final choice = await showCnsSheet<_Choice>(context, (sheet) {
    final a = ArtistsScope.of(sheet).byId(artist.id);
    final state = a?.fatte[group.key]?.state;
    final inQueue = a != null && a.lista == Lists.recuperando && a.tipiRecupero.contains(group.kind);
    Widget option(_Choice action, CnsGlyph glyph, String title, [String? hint]) => SheetOption(
      glyph,
      title,
      hint: hint,
      danger: action == _Choice.hide,
      onTap: () => Navigator.pop(sheet, action),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [
            ReleaseCover(url: r.cover, kind: group.kind),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 5,
                children: [
                  Text(r.title, style: CnsText.state),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ReleaseTag(group.kind, compact: true),
                      Text(releaseDate(group.date), style: CnsText.caption),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            if (inQueue && state != notMine) ...[
              if (state == null) ...[
                option(_Choice.listen, CnsGlyph.check, 'Ascoltato', 'Segna solo questa'),
                option(_Choice.upTo, CnsGlyph.upTo, 'Arrivato qui', 'Segna tutto fino a questa'),
              ] else
                option(_Choice.undo, CnsGlyph.undo, state == skipped ? 'Annulla salto' : 'Annulla ascolto'),
              const Divider(),
            ],
            if (a != null && state != notMine) ...[
              if (state != listened)
                a.ascoltare.containsKey(group.key)
                    ? option(_Choice.later, CnsGlyph.remove, 'Togli da «Da ascoltare»')
                    : option(_Choice.later, CnsGlyph.records, 'Ascolta più tardi', 'La metto in «Da ascoltare»'),
              option(_Choice.vote, CnsGlyph.edit, 'Voto e nota', _voteLabel(a, group.key)),
              const Divider(),
            ],
            option(_Choice.spotify, CnsGlyph.external, 'Apri su Spotify'),
            if (isWebLink(r.link)) option(_Choice.deezer, CnsGlyph.external, 'Apri su Deezer'),
            if (a != null && state != notMine) ...[
              const Divider(),
              option(_Choice.hide, CnsGlyph.hidden, 'Non è suo', 'L’ha fatta un omonimo: la nascondo'),
            ],
          ],
        ),
      ],
    );
  });
  if (!context.mounted || choice == null) return;
  if (choice == _Choice.spotify || choice == _Choice.deezer) {
    return openLink(context, choice == _Choice.spotify ? spotifySearchUrl(artist.nome, r.title) : r.link);
  }
  if (choice == _Choice.later) {
    return toggleLater(context, artist.id, group.key, r, group.kind, now: now?.call());
  }
  if (choice == _Choice.vote) return editVote(context, artist.id, group.key, r.title, now: now?.call());
  if (choice == _Choice.hide) {
    final ok = await confirmAction(
      context,
      title: 'Nascondere «${r.title}»?',
      message:
          'È di un omonimo: non comparirà più nella discografia né nel segnalibro. '
          'Puoi rimetterla da «Nascoste perché non sue», in fondo alla discografia.',
      titleStyle: CnsText.heavyDialog,
      confirm: 'Nascondi',
    );
    if (!ok || !context.mounted) return;
  }
  // Another device may have moved the artist or changed the queue while the sheet was open.
  final a = store.byId(artist.id);
  if (a == null) return;
  final marks = a.fatte;
  final key = group.key;
  if (marks[key]?.state == notMine) return;
  final time = now?.call() ?? DateTime.now().millisecondsSinceEpoch;
  if (choice == _Choice.hide) {
    await saveBookmark(context, a, mark(marks, key, notMine, time));
    return;
  }
  if (a.lista != Lists.recuperando) return;
  final groups = groupReleases(discos.entry(a.id).releases, a.nome);
  final queue = queueOf(groups, marks, a.tipiRecupero);
  if (!queue.all.any((g) => g.key == key)) return;
  if (choice == _Choice.undo) {
    await saveBookmark(context, a, unmark(marks, key));
  } else if (!marks.containsKey(key)) {
    await saveBookmark(
      context,
      a,
      choice == _Choice.upTo ? markUpTo(queue.all, key, marks, time) : mark(marks, key, listened, time),
    );
  }
}
