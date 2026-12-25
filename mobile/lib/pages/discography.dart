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
import '../widgets/vinyl.dart' show Vinyl;
import 'bookmark.dart';
import 'novita_page.dart' show NewsScope;
import 'release_menu.dart';
import 'tracks_page.dart';
import 'widgets.dart';

void openTracks(BuildContext context, SavedArtist a, ReleaseGroup group, int Function()? now) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => TracksPage(
        artistId: a.id,
        group: group,
        now: now,
        tickable: a.lista == Lists.recuperando && a.tipiRecupero.contains(group.kind),
      ),
    ),
  );
}

/// Keep the hidden section independent of the selected kind or sort order.
class Discography extends StatefulWidget {
  const Discography({super.key, required this.artist, required this.groups, required this.queue, this.now});
  final SavedArtist artist;
  final List<ReleaseGroup> groups;
  final BookmarkQueue? queue;
  final int Function()? now;

  @override
  State<Discography> createState() => _DiscographyState();
}

class _DiscographyState extends State<Discography> {
  String _kind = '';
  bool? _oldestFirst;

  @override
  Widget build(BuildContext context) {
    final a = widget.artist;
    final discos = DiscographyScope.of(context);
    final entry = discos.entry(a.id);
    final marks = a.fatte;
    final groups = visibleGroups(widget.groups, marks);
    final hidden = widget.groups.where((g) => marks[g.key]?.state == notMine).toList();
    final counts = countKinds(groups);
    final kind = counts.containsKey(_kind) ? _kind : '';
    final catchUp = a.lista == Lists.recuperando;
    final oldest = _oldestFirst ?? catchUp;
    final rows = arrange(groups, kind: kind, oldestFirst: oldest);
    final news = NewsScope.of(context);
    final fresh = {for (final n in artistNews(a, news).where(news.isUnseen)) newsKey(n, a.nome)};
    final songs = a.canzoni;
    final chosen = a.tipiRecupero;
    return SliverList.list(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Discografia', style: CnsText.state),
              if (entry.state == LoadState.error) ...[
                const SizedBox(height: 14),
                RetryCard(
                  title: 'Discografia non caricata',
                  detail: 'Deezer non risponde. Riprova tra qualche minuto.',
                  onRetry: () => discos.ensure(a.id, force: true),
                ),
              ] else if (entry.state != LoadState.ok)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    spacing: 10,
                    children: [
                      Vinyl(size: 40, spinning: true),
                      Expanded(child: Text('Carico la discografia da Deezer…', style: CnsText.subtitle)),
                    ],
                  ),
                )
              else ...[
                if (groups.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final key in ['', ...kinds.keys.where(counts.containsKey)])
                        KindPill(
                          key,
                          label: key.isEmpty ? 'Tutte ${groups.length}' : '${kinds[key]!.plural} ${counts[key]}',
                          selected: kind == key,
                          onSelected: (_) => setState(() => _kind = key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  CnsSegments<bool>(
                    labels: {
                      for (final first in [catchUp, !catchUp]) first: first ? 'Dalla più vecchia' : 'Dalla più recente',
                    },
                    value: oldest,
                    onChanged: (value) => setState(() => _oldestFirst = value),
                  ),
                ],
                const SizedBox(height: 8),
                if (entry.error != null && entry.savedAt != null)
                  _CopyWarning(entry.savedAt!)
                else if (entry.savedAt != null)
                  Text('Aggiornata il ${dateTimeLabel(entry.savedAt!)}', style: CnsText.caption),
                if (entry.loading) const Center(child: Vinyl(size: 32, spinning: true)),
                if (widget.groups.isEmpty) const Text('Nessuna uscita su Deezer.', style: CnsText.subtitle),
              ],
            ],
          ),
        ),
        for (final g in rows)
          _ReleaseRow(
            key: ValueKey(g.key),
            artist: a,
            group: g,
            now: widget.now,
            next: widget.queue?.next?.key == g.key,
            state: catchUp && chosen.contains(g.kind) ? marks[g.key]?.state : null,
            fresh: a.lista == Lists.controllare && fresh.contains(g.key),
            ticks: tickLabel(songs, g, discos.trackCount(g.main.id)),
          ),
        if (hidden.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Column(
              children: [
                const Divider(),
                Disclosure(
                  'Nascoste perché non sue: ${hidden.length}',
                  child: Column(
                    children: [
                      for (final g in arrange(hidden, oldestFirst: oldest))
                        Row(
                          spacing: 12,
                          children: [
                            Expanded(child: _Version(g.main)),
                            CnsButton(
                              'Rimetti',
                              tone: ButtonTone.secondary,
                              compact: true,
                              onPressed: () => saveBookmark(context, a, unmark(marks, g.key)),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CopyWarning extends StatelessWidget {
  const _CopyWarning(this.when);
  final DateTime when;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: CnsColors.yellow.withAlpha(85)),
      color: CnsColors.yellow.withAlpha(26),
    ),
    child: Row(
      spacing: 10,
      children: [
        const CnsIcon(CnsGlyph.warning, color: CnsColors.yellow),
        Expanded(
          child: Text(
            'Deezer non risponde: questa è la copia del ${dateTimeLabel(when)}.',
            style: CnsText.detail.copyWith(color: CnsColors.yellow),
          ),
        ),
      ],
    ),
  );
}

class _ReleaseRow extends StatelessWidget {
  const _ReleaseRow({
    super.key,
    required this.artist,
    required this.group,
    required this.next,
    required this.state,
    required this.fresh,
    required this.ticks,
    required this.now,
  });
  final SavedArtist artist;
  final ReleaseGroup group;
  final bool next, fresh;
  final String? state, ticks;
  final int Function()? now;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final r = g.main;
    final count = g.versions.length;
    final detail = [
      releaseDate(g.date, yearOnly: artist.lista == Lists.recuperando),
      if (ticks != null && state == null) ticks!,
      if (voteOf(artist, g.key).$1 case final vote when vote > 0) 'Voto $vote',
      if (r.explicit) '🅴',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: next ? CnsColors.accent.withAlpha(18) : null,
          padding: const EdgeInsets.only(left: 20, right: 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: next ? 'Prossima' : null,
                  child: InkWell(
                    onTap: () => openTracks(context, artist, g, now),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        spacing: 12,
                        children: [
                          ReleaseCover(url: r.cover, kind: g.kind, size: 48),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  r.title,
                                  style: state == skipped
                                      ? CnsText.button.copyWith(
                                          color: CnsColors.faint,
                                          decoration: TextDecoration.lineThrough,
                                        )
                                      : CnsText.button,
                                ),
                                Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    ReleaseTag(g.kind, compact: true),
                                    Text(detail, style: CnsText.caption),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (fresh) const StatusTag('Nuova'),
                          if (state != null)
                            Semantics(
                              label: state == skipped ? 'Saltato' : 'Ascoltato',
                              child: CnsIcon(
                                state == skipped ? CnsGlyph.skip : CnsGlyph.check,
                                color: state == skipped ? CnsColors.faint : CnsColors.accent,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Opzioni di ${r.title}',
                icon: const CnsIcon(CnsGlyph.more, size: 22, color: CnsColors.textMuted),
                onPressed: () => releaseMenu(context, artist, g, now: now),
              ),
            ],
          ),
        ),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.only(left: 80, right: 20),
            child: Disclosure(
              '+$count ${count == 1 ? 'versione' : 'versioni'}',
              color: CnsColors.accent,
              child: Column(
                children: [
                  for (final v in g.versions)
                    InkWell(
                      onTap: isWebLink(v.link) ? () => openLink(context, v.link) : null,
                      child: Row(
                        children: [
                          Expanded(child: _Version(v)),
                          if (isWebLink(v.link)) const CnsIcon(CnsGlyph.external, size: 16, color: CnsColors.textMuted),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Version extends StatelessWidget {
  const _Version(this.release);
  final Release release;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(release.title, style: CnsText.smallButton),
        Text(releaseDate(release.date), style: CnsText.caption),
      ],
    ),
  );
}
