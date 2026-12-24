// The parts of the artist page that only show and save: the page (artist_page.dart) puts them together.
import 'package:flutter/material.dart';
import '../data/artists.dart';
import '../data/deezer.dart' show thousands;
import '../data/news.dart';
import '../data/release_labels.dart';
import '../data/discografia.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import 'bookmark.dart';
import 'discography.dart';
import 'account_pages.dart' show attempt;
import 'list_pages.dart';
import 'widgets.dart';

/// Photo, name, a line about the artist and the links to listen.
class ArtistHero extends StatelessWidget {
  const ArtistHero({super.key, required this.a, required this.visible, required this.today, required this.failed});

  final SavedArtist a;
  final List<ReleaseGroup> visible;
  final DateTime today;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final last = arrange(visible).firstOrNull;
    final types = [
      for (final k in kinds.keys)
        if (a.tipiRecupero.contains(k)) k == 'ep' ? 'EP' : kinds[k]!.plural.toLowerCase(),
    ];
    final summary = [
      if (a.fan > 0) '${thousands(a.fan)} fan',
      if (failed)
        'In ${Lists.labels[a.lista]}'
      else if (a.lista == Lists.recuperando)
        types.length == 2 ? types.join(types.last == 'EP' ? ' ed ' : ' e ') : types.join(', ')
      else if (last != null && last.date.isNotEmpty)
        'ultima uscita il ${releaseDate(last.date, today: today)}',
    ];
    return Column(
      children: [
        ArtistPhoto(url: a.foto, name: a.nome, size: failed ? 88 : 112),
        const SizedBox(height: 12),
        Text(a.nome, style: failed ? CnsText.pick : CnsText.confirmation, textAlign: TextAlign.center),
        if (summary.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(summary.join(' · '), style: CnsText.detail, textAlign: TextAlign.center),
        ],
        if (!failed) ...[const SizedBox(height: 10), MusicLinks(spotify: spotifySearchUrl(a.nome, ''), deezer: a.link)],
        const SizedBox(height: 14),
      ],
    );
  }
}

/// The bookmark: how far the discography is and the next release.
class BookmarkCard extends StatelessWidget {
  const BookmarkCard({super.key, required this.a, required this.queue, required this.failed, required this.onMark, this.now});

  final SavedArtist a;
  final BookmarkQueue? queue;
  final bool failed;
  final void Function(Fatte marks) onMark; // "Ascoltato" and "Salta"
  final int Function()? now; // the clock of the bookmark (fixed in the tests)

  int get _now => now?.call() ?? DateTime.now().millisecondsSinceEpoch;

  @override
  Widget build(BuildContext context) {
    final q = queue;
    final marks = a.fatte;
    final g = q?.next;
    final progress = q != null && q.total > 0;
    final previous = undoLast(marks);
    final songs = g == null ? null : tickLabel(a.canzoni, g, DiscographyScope.of(context).trackCount(g.main.id));
    return CnsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: Text('SEGNALIBRO', style: CnsText.eyebrow.copyWith(color: CnsColors.accent)),
              ),
              if (progress)
                Semantics(
                  container: true,
                  label:
                      '${q.done} di ${q.total} (${q.percent}%) · ascoltate ${q.listenedCount}, saltate ${q.skippedCount}',
                  excludeSemantics: true,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${q.done}'),
                        TextSpan(
                          text: '/${q.total}',
                          style: CnsText.state.copyWith(color: CnsColors.faint),
                        ),
                      ],
                    ),
                    style: CnsText.state.copyWith(fontWeight: FontWeight.w800, height: 1.45),
                  ),
                ),
            ],
          ),
          if (progress) BookmarkBar(value: q.done / q.total),
          if (q == null)
            Text(
              failed
                  ? 'Il segnalibro torna appena Deezer risponde. Quello che hai segnato è salvato.'
                  : 'Carico la discografia da Deezer…',
              style: failed ? CnsText.body : CnsText.subtitle,
            )
          else if (q.total == 0)
            const Text('Nessuna uscita da recuperare con i tipi scelti qui sotto.', style: CnsText.subtitle)
          else if (g == null) ...[
            const Text('Discografia finita', style: CnsText.section),
            if (a.fineTenuta)
              const Text(
                'Resta in Recuperando: le uscite nuove compariranno qui, in fondo alla coda.',
                style: CnsText.label,
              )
            else
              CnsButton('Cosa ne facciamo?', tone: ButtonTone.secondary, onPressed: () => showFinished(context, a.id)),
          ] else ...[
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => openTracks(context, a, g, now),
                child: Row(
                  spacing: 14,
                  children: [
                    ReleaseCover(url: g.main.cover, kind: g.kind, size: 86),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          const Text('Prossima da ascoltare', style: CnsText.caption),
                          Text(g.main.title, style: CnsText.pick.copyWith(fontSize: 30)),
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ReleaseTag(g.kind, compact: true),
                              Text(
                                [releaseDate(g.date, yearOnly: true), if (songs != null) songs].join(' · '),
                                style: CnsText.caption,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const CnsIcon(CnsGlyph.next, color: CnsColors.faint, size: 22),
                  ],
                ),
              ),
            ),
            ActionPair(
              CnsButton(
                'Ascoltato',
                glyph: CnsGlyph.check,
                onPressed: () => onMark(mark(marks, g.key, listened, _now)),
              ),
              CnsButton(
                'Salta',
                glyph: CnsGlyph.skip,
                tone: ButtonTone.secondary,
                onPressed: () => onMark(mark(marks, g.key, skipped, _now)),
              ),
            ),
          ],
          if (q != null && previous.$2 != null)
            TextButton(
              onPressed: () => saveBookmark(context, a, previous.$1),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 6,
                children: [
                  const CnsIcon(CnsGlyph.undo, color: CnsColors.textMuted, size: 16),
                  Flexible(
                    child: Text('Annulla l’ultimo', style: CnsText.pill.copyWith(color: CnsColors.textMuted)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The kinds of release: to catch up (Recuperando) or to be told about (Controllare).
class KindPreferences extends StatelessWidget {
  const KindPreferences({super.key, required this.a});

  final SavedArtist a;

  @override
  Widget build(BuildContext context) {
    final catchUp = a.lista == Lists.recuperando;
    final chosen = catchUp ? a.tipiRecupero : a.tipiAvviso;
    void change(String key, bool on) {
      final next = on ? [...chosen, key] : chosen.where((k) => k != key).toList();
      if (next.isEmpty) {
        say(
          context,
          catchUp
              ? 'Lascia almeno un tipo da recuperare.'
              : 'Lascia almeno un tipo: per non ricevere avvisi, sposta l’artista in Recuperando o Archivio.',
        );
        return;
      }
      attempt(context, () => ArtistsScope.of(context).update(a.id, {catchUp ? 'tipi_recupero' : 'tipi_avviso': next}));
    }

    return Padding(
      padding: EdgeInsets.only(top: catchUp ? 14 : 0),
      child: CnsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(catchUp ? 'Cosa recuperare' : 'Avvisi', style: CnsText.section),
            if (!catchUp) ...[
              const SizedBox(height: 10),
              Text(
                'Ti arriva una notifica quando ${a.nome} pubblica un’uscita di questi tipi.',
                style: CnsText.subtitle,
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final k in kinds.keys)
                  KindPill(k, selected: chosen.contains(k), onSelected: (on) => change(k, on)),
              ],
            ),
            if (catchUp) ...[
              const SizedBox(height: 4),
              CnsSwitch(
                'Quando finisco, sposta in Controllare',
                value: a.autoSposta,
                onChanged: (v) => attempt(context, () => ArtistsScope.of(context).update(a.id, {'auto_sposta': v})),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A release announced for a day to come.
class ComingCard extends StatelessWidget {
  const ComingCard({super.key, required this.n, required this.today});

  final NewsItem n;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final isToday = n.data == isoDay(today);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: InkWell(
        onTap: isWebLink(n.link) ? () => openLink(context, n.link) : null,
        child: CnsCard(
          padding: 14,
          child: Row(
            spacing: 12,
            children: [
              ReleaseCover(url: n.copertina, kind: n.tipo, size: 54),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusTag('In arrivo', color: CnsColors.aqua),
                    const SizedBox(height: 4),
                    Text(n.titolo, style: CnsText.artist),
                    Text('${kinds[n.tipo]?.label ?? 'Uscita'} · ${comingDate(n.data, today)}', style: CnsText.label),
                    if (isToday)
                      MusicLinks(
                        spotify: n.spotify.isNotEmpty ? n.spotify : spotifySearchUrl(n.artista, n.titolo),
                        deezer: '',
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The list the artist is in.
class ListChoice extends StatelessWidget {
  const ListChoice({super.key, required this.a});

  final SavedArtist a;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      const Text('LISTA', style: CnsText.eyebrow),
      const SizedBox(height: 6),
      CnsSegments<String>(
        labels: Lists.labels,
        value: a.lista,
        onChanged: (value) => attempt(context, () => ArtistsScope.of(context).update(a.id, {'lista': value})),
      ),
    ],
  );
}
