import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/discografia.dart' show Release, spotifySearchUrl;
import '../data/news.dart';
import '../data/release_labels.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'account_pages.dart' show attempt;
import 'app_info.dart';
import 'artist_page.dart';
import 'calendar_page.dart';
import 'list_pages.dart' show ArtistsScope;
import 'listen_later.dart' show toggleLater;
import 'widgets.dart';

/// Gives the pages the Novità and In arrivo (and rebuilds them when they change).
class NewsScope extends InheritedNotifier<NewsStore> {
  const NewsScope({super.key, required NewsStore store, required super.child}) : super(notifier: store);

  static NewsStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<NewsScope>()!.notifier!;
}

/// Novità: the releases GitHub found for the artists in Controllare, the newest first, with
/// the announced ones ("In arrivo") on top, as the web app.
class NovitaPage extends StatelessWidget {
  const NovitaPage({super.key});

  Future<void> _clear(BuildContext context, NewsStore news) async {
    final ok = await confirmAction(
      context,
      title: 'Svuotare le Novità?',
      message: news.novita.length == 1
          ? 'Cancello l’unica uscita nuova, anche nell’app web. Resta nella discografia dell’artista.'
          : 'Cancello tutte le ${news.novita.length} uscite nuove, anche nell’app web. Restano nelle discografie degli artisti.',
      confirm: 'Svuota',
      danger: true,
    );
    if (ok && context.mounted) await attempt(context, news.clear);
  }

  @override
  Widget build(BuildContext context) {
    final news = NewsScope.of(context);
    final coming = news.comingSoon();
    final status = switch (news.state) {
      LoadState.error => PageStatus(
        title: 'Non riesco a leggere le Novità',
        detail: 'Controlla la connessione e riprova.',
        vinyl: const Vinyl(label: CnsColors.redBorder),
        actions: [CnsButton('Riprova', glyph: CnsGlyph.retry, onPressed: news.retry)],
      ),
      LoadState.loading || LoadState.idle => const PageStatus(
        title: 'Carico le Novità',
        detail: 'Un momento.',
        vinyl: Vinyl(arm: true, spinning: true),
      ),
      LoadState.ok when news.novita.isEmpty => const PageStatus(
        title: 'Nessuna novità per ora',
        detail: 'Quando un artista di Controllare pubblica qualcosa, la trovi qui.',
        vinyl: Vinyl(label: CnsColors.surface2),
      ),
      LoadState.ok => null,
    };
    return TabBody(
      index: novitaIndex,
      banner: const UpdateBanner(),
      status: status,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (coming.isNotEmpty || news.novita.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 8),
              child: CnsButton(
                'Calendario delle uscite',
                glyph: CnsGlyph.calendar,
                tone: ButtonTone.link,
                compact: true,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CalendarPage())),
              ),
            ),
          ),
        if (coming.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Eyebrow('In arrivo', color: CnsColors.aqua),
          ),
          for (final n in coming)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: AnnouncementTile(item: n, today: news.today),
            ),
        ],
        if (status == null) ...[
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 8),
            child: Eyebrow(
              'Uscite nuove',
              action: CnsButton('Svuota', tone: ButtonTone.link, compact: true, onPressed: () => _clear(context, news)),
            ),
          ),
          for (final n in news.novita)
            Dismissible(
              key: ValueKey('novita-${n.id}'),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 24),
                color: CnsColors.danger,
                child: const CnsIcon(CnsGlyph.remove, size: 22, color: Colors.white),
              ),
              onDismissed: (_) => attempt(context, () => news.remove(n.id)),
              child: NovitaTile(item: n, today: news.today),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Text('Scorri un’uscita verso sinistra per toglierla.', style: CnsText.finePrint),
          ),
        ],
      ],
    );
  }
}

/// Opens the artist's page, if the artist is still in the lists.
void openNewsArtist(BuildContext context, String artistId, String name) {
  if (ArtistsScope.of(context).byId(artistId) == null) {
    say(context, '$name non è più nelle tue liste.');
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: artistId)));
}

String _spotify(NewsItem n) => n.spotify.isNotEmpty ? n.spotify : spotifySearchUrl(n.artista, n.titolo);

class _ArtistName extends StatelessWidget {
  const _ArtistName(this.item);
  final NewsItem item;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => openNewsArtist(context, item.artistaId, item.artista),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(item.artista, style: CnsText.detail),
    ),
  );
}

/// One Novità: cover, kind and date, title, artist, when it was notified, Spotify and Deezer.
class NovitaTile extends StatelessWidget {
  const NovitaTile({super.key, required this.item, required this.today});

  final NewsItem item;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final n = item;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: CnsColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          ReleaseCover(url: n.copertina, kind: n.tipo, size: 64),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ReleaseTag(n.tipo, compact: true),
                    Text(releaseDate(n.data, today: today), style: CnsText.caption),
                  ],
                ),
                const SizedBox(height: 4),
                Text(n.titolo, style: CnsText.artist),
                _ArtistName(n),
                if (n.notificata != null)
                  Text('notificata il ${momentLabel(n.notificata!, today)}', style: CnsText.small),
                const SizedBox(height: 6),
                MusicLinks(spotify: _spotify(n), deezer: n.link),
                _Later(n),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Ascolta più tardi" of a Novità, while its artist is in the lists.
class _Later extends StatelessWidget {
  const _Later(this.item);
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final n = item, a = ArtistsScope.of(context).byId(n.artistaId);
    if (a == null) return const SizedBox();
    final key = newsKey(n, a.nome);
    final r = Release(id: n.id, title: n.titolo, type: n.tipo, date: n.data, cover: n.copertina, link: n.link);
    return CnsButton(
      a.ascoltare.containsKey(key) ? 'Togli da «Da ascoltare»' : 'Ascolta più tardi',
      glyph: CnsGlyph.records,
      tone: ButtonTone.link,
      compact: true,
      onPressed: () => toggleLater(context, a.id, key, r, n.tipo),
    );
  }
}

/// One announced release: when it comes out, Spotify and Apple Music (iTunes pre-order).
class AnnouncementTile extends StatelessWidget {
  const AnnouncementTile({super.key, required this.item, required this.today});

  final NewsItem item;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final n = item;
    final isToday = n.data == isoDay(today);
    final (weekday, day, month) = dateTile(n.data);
    final color = isToday ? CnsColors.accent : CnsColors.aqua;
    final small = CnsText.count.copyWith(color: color);
    return CnsCard(
      padding: 14,
      border: isToday ? CnsColors.accent.withAlpha(0x66) : CnsColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              ReleaseCover(url: n.copertina, kind: n.tipo, size: 72),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusTag(isToday ? 'Esce oggi' : 'In arrivo', color: color),
                        ReleaseTag(n.tipo, compact: true),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(n.titolo, style: CnsText.state),
                    _ArtistName(n),
                  ],
                ),
              ),
              Semantics(
                label: comingDate(n.data, today),
                excludeSemantics: true,
                child: Container(
                  width: 58,
                  constraints: const BoxConstraints(minHeight: 64),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color.withAlpha(0x1F), borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(weekday.toUpperCase(), style: small),
                      Text(day, style: CnsText.day.copyWith(color: color)),
                      Text(month.toUpperCase(), style: small),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Text(
            isToday
                ? 'Se non la trovi ancora, riprova più tardi.'
                : 'Ti avviso il giorno dell’uscita, poi la trovi qui sotto.',
            style: CnsText.label,
          ),
          MusicLinks(spotify: _spotify(n), deezer: n.link, store: 'Apple Music'),
          if (!isToday) CalendarButton(n),
        ],
      ),
    );
  }
}
