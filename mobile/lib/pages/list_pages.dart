import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/deezer.dart';
import '../data/discografia.dart';
import '../data/news.dart';
import '../data/release_labels.dart';
import 'novita_page.dart' show NewsScope;
import '../data/segnalibro.dart' show queueOf, visibleGroups;
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'app_info.dart';
import 'artist_page.dart';
import 'import_page.dart';
import 'listen_later.dart';
import 'random_pick.dart';
import 'search_page.dart';
import 'widgets.dart';
export '../widgets/artwork.dart' show ArtistPhoto;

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

/// Controllare or Recuperando: the artists in the list, with the buttons to add more.
class ArtistListPage extends StatelessWidget {
  const ArtistListPage({super.key, required this.lista});

  final String lista;

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final catchUp = lista == Lists.recuperando;
    final list = store.inList(lista);
    final archived = !catchUp && store.state == LoadState.ok ? store.inList(Lists.archivio) : const <SavedArtist>[];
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
          const LaterCard(),
          if (catchUp) const _RandomCard() else _LastCheck(count: list.length),
          for (final a in list) ArtistTile(artist: a),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Divider(),
          Disclosure(
            'Archivio (${archived.length})',
            style: CnsText.smallButton,
            detail: 'Niente avvisi per questi artisti.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final a in archived) ArtistTile(artist: a)],
            ),
          ),
        ],
      ],
    );
  }
}

class _LastCheck extends StatelessWidget {
  const _LastCheck({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final news = NewsScope.of(context);
    final check = news.lastCheck?.toLocal();
    final countLabel = count == 1 ? '1 artista' : '$count artisti';
    var when = '';
    if (check != null) {
      final label = dateTimeLabel(check);
      when = isoDay(check) == isoDay(news.today) ? 'oggi ${label.substring(11)}' : 'il $label';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        spacing: 8,
        children: [
          if (check != null)
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: CnsColors.accent),
            ),
          Expanded(
            child: Text(check == null ? countLabel : '$countLabel · ultimo controllo $when', style: CnsText.caption),
          ),
        ],
      ),
    );
  }
}

class _RandomCard extends StatelessWidget {
  const _RandomCard();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: () => showRandomPick(context),
        child: CnsCard(
          padding: 14,
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: CnsColors.green, borderRadius: BorderRadius.circular(14)),
                child: const CnsIcon(CnsGlyph.shuffle, size: 24, color: Colors.white),
              ),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text('Cosa ascolto adesso?', style: CnsText.toolbar),
                    Text('Un’uscita a caso tra quelle che ti mancano', style: CnsText.detail),
                  ],
                ),
              ),
              const CnsIcon(CnsGlyph.next, color: CnsColors.textMuted),
            ],
          ),
        ),
      ),
    ),
  );
}

class ArtistTile extends StatelessWidget {
  const ArtistTile({super.key, required this.artist});
  final SavedArtist artist;

  @override
  Widget build(BuildContext context) {
    final a = artist;
    final catchUp = a.lista == Lists.recuperando;
    final watched = a.lista == Lists.controllare;
    final news = NewsScope.of(context);
    final items = watched ? artistNews(a, news) : <NewsItem>[];
    final entry = DiscographyScope.of(context).ensure(a.id);
    final groups = groupReleases(entry.releases, a.nome);
    final marks = a.fatte;
    final queue = watched || entry.state != LoadState.ok ? null : queueOf(groups, marks, a.tipiRecupero);
    var detail = a.nota.isNotEmpty ? a.nota : (a.fan > 0 ? fansLabel(a.fan) : '');
    if (watched && a.nota.isEmpty) {
      final last = arrange(visibleGroups(groups, marks)).firstOrNull;
      final latest = (items..sort((x, y) => y.data.compareTo(x.data))).firstOrNull;
      final fromNews = latest != null && (last == null || latest.data.compareTo(last.date) >= 0);
      final title = fromNews ? latest.titolo : last?.main.title;
      final date = fromNews ? latest.data : last?.date;
      if (title != null) {
        final when = date == null || date.isEmpty ? '' : ' · ${releaseDate(date, today: news.today)}';
        detail = 'Ultima uscita: $title$when';
      }
    } else if (queue != null) {
      if (queue.finished) {
        detail = 'Discografia finita';
      } else if (queue.total > 0) {
        if (!catchUp) detail = '${queue.listenedCount} di ${queue.total} ascoltate';
      } else if (groups.isNotEmpty) {
        detail = 'Niente da recuperare';
      }
    }
    final progress = catchUp && queue != null && queue.total > 0;
    final next = progress ? queue.next : null;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: a.id))),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: catchUp ? 12 : 10),
          child: Row(
            crossAxisAlignment: catchUp ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            spacing: 12,
            children: [
              ArtistPhoto(url: a.foto, name: a.nome),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(child: Text(a.nome, style: CnsText.artist)),
                        if (progress)
                          Text(
                            '${queue.done}/${queue.total}',
                            style: CnsText.button.copyWith(color: CnsColors.textMuted),
                          ),
                      ],
                    ),
                    if (progress) BookmarkBar(value: queue.done / queue.total, height: 4),
                    if (next != null)
                      Text.rich(
                        TextSpan(
                          text: 'Prossima: ',
                          children: [
                            TextSpan(
                              text:
                                  '${next.main.title}${next.date.isEmpty ? '' : ' · ${releaseDate(next.date, yearOnly: true)}'}',
                              style: const TextStyle(color: CnsColors.text),
                            ),
                          ],
                        ),
                        style: CnsText.detail,
                      )
                    else if (detail.isNotEmpty)
                      Text(
                        detail,
                        style: (watched ? CnsText.caption : CnsText.detail).copyWith(
                          fontStyle: a.nota.isNotEmpty && detail == a.nota ? FontStyle.italic : null,
                        ),
                      ),
                  ],
                ),
              ),
              if (items.any(news.isUnseen)) const StatusTag('Nuova'),
              if (!catchUp) const CnsIcon(CnsGlyph.next, color: CnsColors.faint),
            ],
          ),
        ),
      ),
    );
  }
}
