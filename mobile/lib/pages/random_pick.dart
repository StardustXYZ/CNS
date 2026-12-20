import 'dart:math';

import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/discografia.dart';
import '../data/discography_store.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../data/release_labels.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import 'bookmark.dart';
import 'artist_page.dart';
import 'list_pages.dart' show ArtistsScope;
import 'widgets.dart';

/// One release still to listen to, of one artist in Recuperando.
class Pick {
  const Pick(this.artist, this.group, this.position, this.total);

  final int position, total;
  final SavedArtist artist;
  final ReleaseGroup group;
}

/// Every release not done yet in the queues of the artists in Recuperando (only the ones
/// whose discography is already on the phone); with [onlyAlbums], albums and EPs only.
List<Pick> candidates(List<SavedArtist> recuperando, DiscographyStore discos, {bool onlyAlbums = false}) {
  final picks = <Pick>[];
  for (final a in recuperando) {
    final entry = discos.entry(a.id);
    if (entry.state != LoadState.ok) continue;
    final marks = a.fatte;
    final queue = queueOf(groupReleases(entry.releases, a.nome), marks, a.tipiRecupero);
    for (final (index, g) in queue.all.indexed) {
      if (marks.containsKey(g.key)) continue;
      if (!onlyAlbums || g.kind == 'album' || g.kind == 'ep') picks.add(Pick(a, g, index + 1, queue.total));
    }
  }
  return picks;
}

/// "Cosa ascolto adesso?": a release chosen at random among the ones still to listen to.
Future<void> showRandomPick(BuildContext context, {Random? random, int Function()? now}) =>
    showCnsSheet<void>(context, (_) => _RandomPick(random: random ?? Random(), now: now));

class _RandomPick extends StatefulWidget {
  const _RandomPick({required this.random, this.now});

  final Random random;
  final int Function()? now;

  @override
  State<_RandomPick> createState() => _RandomPickState();
}

class _RandomPickState extends State<_RandomPick> {
  bool _onlyAlbums = false;
  Pick? _pick;
  String? _lastKey;

  void _choose(List<Pick> all) {
    // Another one, not the same as before (when there is a choice)
    final others = all.length > 1 ? all.where((p) => '${p.artist.id}/${p.group.key}' != _lastKey).toList() : all;
    final pick = others.isEmpty ? null : others[widget.random.nextInt(others.length)];
    _pick = pick;
    _lastKey = pick == null ? null : '${pick.artist.id}/${pick.group.key}';
  }

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final discos = DiscographyScope.of(context);
    final recuperando = store.inList(Lists.recuperando);
    for (final a in recuperando) {
      discos.ensure(a.id); // the discographies not on the phone yet arrive meanwhile
    }
    final all = candidates(recuperando, discos, onlyAlbums: _onlyAlbums);
    // The pick is kept until "Un'altra"; if it was just marked, or the filter excludes it, a new one
    _pick = all.where((p) => '${p.artist.id}/${p.group.key}' == _lastKey).firstOrNull;
    if (_pick == null) _choose(all);
    final pick = _pick;
    final loading = recuperando.any((a) => discos.entry(a.id).loading);
    final errors = recuperando.where((a) => discos.entry(a.id).state == LoadState.error);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Cosa ascolto adesso?', style: CnsText.dialog),
        const SizedBox(height: 12),
        CnsSwitch(
          'Solo album ed EP',
          value: _onlyAlbums,
          onChanged: (v) => setState(() {
            _onlyAlbums = v;
            _lastKey = null;
          }),
        ),
        const SizedBox(height: 20),
        if (pick == null) ...[
          if (!loading && errors.isNotEmpty)
            RetryCard(
              title: 'Discografie non caricate',
              detail: 'Deezer non risponde. Riprova tra qualche minuto.',
              onRetry: () {
                for (final a in errors) {
                  discos.ensure(a.id, force: true);
                }
              },
            )
          else
            Text(
              loading
                  ? 'Carico le discografie da Deezer…'
                  : recuperando.isEmpty
                  ? 'Nessun artista in Recuperando.'
                  : _onlyAlbums
                  ? 'Non ci sono album o EP da ascoltare.'
                  : 'Nessuna uscita da recuperare.',
              textAlign: TextAlign.center,
              style: CnsText.subtitle,
            ),
        ] else ...[
          Center(
            child: ReleaseCover(url: pick.group.main.cover, kind: pick.group.kind, size: 182),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              ReleaseTag(pick.group.kind, compact: true),
              Text(releaseDate(pick.group.date, yearOnly: true), style: CnsText.caption),
            ],
          ),
          const SizedBox(height: 10),
          Text(pick.group.main.title, textAlign: TextAlign.center, style: CnsText.pick),
          Tooltip(
            message: 'Apri ${pick.artist.nome}',
            child: InkWell(
              onTap: () {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: pick.artist.id)));
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    '${pick.artist.nome} · ${pick.position}ª di ${pick.total} nel segnalibro',
                    style: CnsText.subtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          CnsButton(
            'Apri su Spotify',
            glyph: CnsGlyph.external,
            onPressed: () => openLink(context, spotifySearchUrl(pick.artist.nome, pick.group.main.title)),
          ),
          const SizedBox(height: 14),
          ActionPair(
            CnsButton(
              'Ascoltato',
              glyph: CnsGlyph.check,
              tone: ButtonTone.secondary,
              onPressed: () async {
                final now = widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch;
                final marks = mark(pick.artist.fatte, pick.group.key, listened, now);
                if (!await saveBookmark(context, pick.artist, marks) || !context.mounted) return;
                final a = store.byId(pick.artist.id);
                if (a == null || a.lista != Lists.recuperando) return;
                final groups = groupReleases(discos.entry(a.id).releases, a.nome);
                if (!a.fineTenuta && queueOf(groups, marks, a.tipiRecupero).finished) {
                  showFinished(context, a.id);
                } else {
                  say(context, '${pick.group.main.title} segnata come ascoltata.');
                }
              },
            ),
            CnsButton(
              'Un’altra',
              glyph: CnsGlyph.shuffle,
              tone: ButtonTone.secondary,
              onPressed: all.length > 1 ? () => setState(() => _choose(all)) : null,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            all.length == 1 ? 'Scelta tra 1 uscita che ti manca' : 'Scelta tra ${all.length} uscite che ti mancano',
            textAlign: TextAlign.center,
            style: CnsText.finePrint,
          ),
        ],
      ],
    );
  }
}
