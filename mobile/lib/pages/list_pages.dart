import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/deezer.dart';
import '../data/discografia.dart' show groupReleases;
import '../data/segnalibro.dart' show queueOf;
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'app_info.dart';
import 'artist_page.dart';
import 'import_page.dart';
import 'random_pick.dart';
import 'search_page.dart';
import 'widgets.dart';

/// Gives the pages the account's artists (and rebuilds them when they change).
class ArtistsScope extends InheritedNotifier<ArtistStore> {
  const ArtistsScope({super.key, required ArtistStore store, required super.child}) : super(notifier: store);

  static ArtistStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ArtistsScope>()!.notifier!;
}

/// Gives the pages Deezer (a fake one in the tests).
class DeezerScope extends InheritedWidget {
  const DeezerScope({super.key, required this.api, required super.child});

  final DeezerApi api;

  static DeezerApi of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DeezerScope>()!.api;

  @override
  bool updateShouldNotify(DeezerScope oldWidget) => api != oldWidget.api;
}

/// The photo of an artist, round; a microphone while it loads or without a photo.
class ArtistPhoto extends StatelessWidget {
  const ArtistPhoto({super.key, required this.url, this.size = 48});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      color: CnsColors.surface2,
      child: Icon(Icons.mic, size: size * 0.5, color: CnsColors.textMuted),
    );
    return ClipOval(
      child: url.isEmpty
          ? placeholder
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(), // small in memory: lists can be long
              errorBuilder: (_, _, _) => placeholder,
              loadingBuilder: (_, child, progress) => progress == null ? child : placeholder,
            ),
    );
  }
}

/// Controllare or Recuperando: the artists in the list, with the buttons to add more.
class ArtistListPage extends StatelessWidget {
  const ArtistListPage({super.key, required this.lista});

  final String lista;

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final catchUp = lista == Lists.recuperando;
    final list = store.inList(lista);
    final archived = catchUp ? store.inList(Lists.archivio) : const <SavedArtist>[];
    void add() => Navigator.push(context, MaterialPageRoute(builder: (_) => SearchPage(lista: lista)));
    void importArtists() => Navigator.push(context, MaterialPageRoute(builder: (_) => ImportPage(lista: lista)));
    final empty = store.state == LoadState.ok && list.isEmpty;
    final status = switch (store.state) {
      LoadState.error => PageStatus(
        vinyl: const Vinyl(label: CnsColors.redBorder),
        title: 'Non riesco a leggere le tue liste',
        detail: 'Controlla la connessione. I tuoi artisti sono al sicuro nell’account.',
        actions: [CnsButton('Riprova', glyph: CnsGlyph.retry, onPressed: store.retry)],
      ),
      LoadState.loading || LoadState.idle => const PageStatus(
        vinyl: Vinyl(arm: true, spinning: true),
        title: 'Carico le tue liste',
        detail: 'Un momento.',
      ),
      LoadState.ok when empty => PageStatus(
        vinyl: Vinyl(arm: catchUp),
        title: catchUp ? 'Nessuna discografia da recuperare' : 'Nessun artista da controllare',
        detail: catchUp
            ? 'Scegli un artista e parti dal primo disco: tengo io il segno.'
            : 'Aggiungi quelli con cui sei in pari: ti avviso a ogni uscita nuova.',
        actions: [
          CnsButton('Aggiungi un artista', glyph: CnsGlyph.add, onPressed: add),
          if (!catchUp)
            CnsButton(
              'Importa da Deezer',
              glyph: CnsGlyph.download,
              tone: ButtonTone.secondary,
              onPressed: importArtists,
            ),
        ],
      ),
      LoadState.ok => null,
    };
    return TabBody(
      index: catchUp ? 1 : 0,
      banner: const UpdateBanner(),
      actions: empty
          ? const []
          : [
              HeaderAction(CnsGlyph.download, 'Importa artisti', importArtists),
              HeaderAction(CnsGlyph.add, 'Aggiungi artista', add, primary: true),
            ],
      status: status,
      children: [
        if (status == null) ...[
          if (catchUp)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton.tonalIcon(
                onPressed: () => showRandomPick(context),
                icon: const Icon(Icons.shuffle),
                label: const Text('Cosa ascolto adesso?'),
              ),
            ),
          for (final a in list) ArtistTile(artist: a),
        ],
        if (archived.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Archivio (${archived.length})', style: CnsText.button),
              children: [for (final a in archived) ArtistTile(artist: a)],
            ),
          ),
      ],
    );
  }
}

/// One artist of a list: photo, name, and the note or the fans; in Recuperando, how far the
/// bookmark is and what comes next (as the web app).
class ArtistTile extends StatelessWidget {
  const ArtistTile({super.key, required this.artist});

  final SavedArtist artist;

  @override
  Widget build(BuildContext context) {
    var detail = artist.nota.isNotEmpty ? artist.nota : (artist.fan > 0 ? fansLabel(artist.fan) : '');
    double? progress;
    if (artist.lista == Lists.recuperando) {
      final entry = DiscographyScope.of(context).ensure(artist.id);
      if (entry.state == LoadState.ok) {
        final queue = queueOf(groupReleases(entry.releases, artist.nome), artist.fatte, artist.tipiRecupero);
        if (queue.finished) {
          detail = 'Discografia finita 🎉';
        } else if (queue.next != null) {
          detail = '${queue.done} di ${queue.total} · prossima: ${queue.next!.main.title}';
          progress = queue.percent / 100;
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: CnsColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: CnsColors.border),
      ),
      child: ListTile(
        leading: ArtistPhoto(url: artist.foto),
        title: Text(artist.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: detail.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: CnsColors.textMuted),
                  ),
                  if (progress != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: BookmarkBar(value: progress, height: 4),
                    ),
                ],
              ),
        trailing: const Icon(Icons.chevron_right, color: CnsColors.textMuted),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: artist.id))),
      ),
    );
  }
}
