import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/discografia.dart';
import '../data/release_labels.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart' show Vinyl;
import 'bookmark.dart';
import 'list_pages.dart' show ArtistsScope;
import 'widgets.dart';

/// The songs of one release. In Recuperando each song can be ticked in any order.
class TracksPage extends StatefulWidget {
  const TracksPage({super.key, required this.artistId, required this.group, required this.tickable, this.now});
  final String artistId;
  final ReleaseGroup group;
  final bool tickable;
  final int Function()? now;

  @override
  State<TracksPage> createState() => _TracksPageState();
}

class _TracksPageState extends State<TracksPage> {
  Future<List<Track>>? _tracks;

  @override
  Widget build(BuildContext context) {
    final artist = ArtistsScope.of(context).byId(widget.artistId);
    final group = widget.group;
    final r = group.main;
    final discos = DiscographyScope.of(context);
    final done = artist?.fatte[group.key]?.state;
    final tickable =
        artist != null &&
        widget.tickable &&
        artist.lista == Lists.recuperando &&
        artist.tipiRecupero.contains(group.kind) &&
        done != notMine;
    return Scaffold(
      appBar: CnsAppBar(r.title),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<Track>>(
          future: _tracks ??= discos.tracks(r.id),
          builder: (context, snap) {
            final tracks = snap.data ?? const <Track>[];
            final keys = trackKeys(tracks);
            final ticks = artist?.canzoni[group.key] ?? const <String, int>{};
            final count = keys.where(ticks.containsKey).length;
            final seconds = tracks.fold<int>(0, (sum, t) => sum + t.duration);
            final length = [
              tracks.length == 1 ? '1 canzone' : '${tracks.length} canzoni',
              if (seconds > 0) totalLabel(seconds),
            ].join(' · ');
            final disks = tracks.map((t) => t.disk).toSet();
            final small = MediaQuery.sizeOf(context).width < 370 || MediaQuery.textScalerOf(context).scale(1) > 1.2;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: [
                Row(
                  spacing: 16,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ReleaseCover(url: r.cover, kind: group.kind, size: small ? 86 : 134),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          ReleaseTag(group.kind),
                          Text(r.title, style: small ? CnsText.pick : CnsText.release),
                          Text(
                            [
                              if (artist != null) artist.nome,
                              releaseDate(group.date),
                              if (r.explicit) '🅴',
                            ].join(' · '),
                            style: CnsText.detail,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                MusicLinks(spotify: spotifySearchUrl(artist?.nome ?? '', r.title), deezer: r.link),
                const SizedBox(height: 10),
                if (snap.hasError)
                  RetryCard(
                    title: 'Canzoni non caricate',
                    detail: 'Deezer non risponde. Riprova tra qualche minuto.',
                    onRetry: () => setState(() => _tracks = discos.tracks(r.id)),
                  )
                else if (!snap.hasData)
                  const Center(child: Vinyl(size: 56, spinning: true))
                else if (tracks.isEmpty)
                  const Text('Deezer non ha la lista delle canzoni di questa uscita.', style: CnsText.subtitle)
                else if (tickable)
                  CnsCard(
                    padding: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Text(
                          '$count di ${tracks.length} ${tracks.length == 1 ? 'canzone' : 'canzoni'}',
                          style: CnsText.smallButton,
                        ),
                        BookmarkBar(value: count / tracks.length, height: 4),
                        Text(
                          done == listened && count < tracks.length
                              ? 'Segnata come ascoltata nel segnalibro.'
                              : 'Quando le spunti tutte, l’uscita conta come ascoltata.',
                          style: CnsText.caption,
                        ),
                      ],
                    ),
                  )
                else
                  Text(length, style: CnsText.label),
                const SizedBox(height: 10),
                for (final (i, t) in tracks.indexed) ...[
                  if (disks.length > 1 && (i == 0 || t.disk != tracks[i - 1].disk))
                    Text('Disco ${t.disk}', style: CnsText.smallButton.copyWith(color: CnsColors.accent)),
                  _Song(
                    track: t,
                    number: t.position > 0 ? t.position : i + 1,
                    checked: ticks.containsKey(keys[i]),
                    toggle: !tickable
                        ? null
                        : () {
                            final (songs, marks) = toggleSong(
                              artist.canzoni,
                              artist.fatte,
                              group.key,
                              keys[i],
                              keys,
                              widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch,
                            );
                            saveBookmark(context, artist, marks, songs: songs);
                          },
                  ),
                ],
                if (tickable && seconds > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(totalLabel(seconds), style: CnsText.caption, textAlign: TextAlign.end),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Song extends StatelessWidget {
  const _Song({required this.track, required this.number, required this.checked, required this.toggle});
  final Track track;
  final int number;
  final bool checked;
  final VoidCallback? toggle;

  @override
  Widget build(BuildContext context) {
    final on = checked && toggle != null;
    return Semantics(
      checked: toggle == null ? null : checked,
      child: InkWell(
        onTap: toggle,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(20),
                child: Text('$number', textAlign: TextAlign.end, style: CnsText.trackNumber),
              ),
              Expanded(
                child: Text(
                  '${track.title}${track.explicit ? ' 🅴' : ''}',
                  style: on ? CnsText.body.copyWith(color: CnsColors.textMuted) : CnsText.body,
                ),
              ),
              Text(durationLabel(track.duration), style: CnsText.trackNumber),
              if (toggle != null)
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? CnsColors.green : null,
                    borderRadius: BorderRadius.circular(7),
                    border: on ? null : Border.all(color: CnsColors.border, width: 2),
                  ),
                  child: on ? const CnsIcon(CnsGlyph.check, size: 16, color: Colors.white) : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
