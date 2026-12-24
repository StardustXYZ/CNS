import 'dart:async';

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
import '../widgets/navigation.dart';
import 'bookmark.dart';
import 'compare_in.dart';
import 'discography.dart';
import 'account_pages.dart' show attempt;
import 'list_pages.dart';
import 'novita_page.dart';
import 'related_artists.dart';
import 'widgets.dart';

/// The page of one artist, as in the web app: bookmark (Recuperando) or alerts (Controllare),
/// list, note, the discography with the versions merged, and the way to remove the artist.
class ArtistPage extends StatefulWidget {
  const ArtistPage({super.key, required this.artistId, this.now});

  final String artistId;
  final int Function()? now; // the clock of the bookmark (fixed in the tests)

  @override
  State<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<ArtistPage> {
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  String? _noteSaved; // the note as it is in Firebase, to save only real changes
  final _scroll = ScrollController();
  bool _prompted = false;
  bool _leaving = false;
  Timer? _justMarked; // running for a moment after "Ascoltato" or "Salta"

  int get _now => widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _noteFocus.addListener(() {
      if (!_noteFocus.hasFocus) _saveNote(); // as the web app: when leaving the box
    });
  }

  @override
  void dispose() {
    _justMarked?.cancel();
    _saveNote(quiet: true);
    _scroll.dispose();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  /// "Ascoltato" and "Salta": afterwards the same buttons are already about the next release, so a
  /// tap too close is a double tap and does not count.
  void _mark(SavedArtist a, Fatte marks) {
    if (_justMarked?.isActive ?? false) return;
    _justMarked = Timer(const Duration(milliseconds: 500), () {});
    saveBookmark(context, a, marks);
  }

  void _saveNote({bool quiet = false}) {
    final store = _store;
    final text = _note.text.trim();
    if (store == null || _noteSaved == null || text == _noteSaved) return;
    _noteSaved = text;
    store
        .update(widget.artistId, {'nota': text})
        .then((_) {
          if (!quiet && mounted) say(context, 'Nota salvata.');
        })
        .catchError((Object err) {
          if (!quiet && mounted) say(context, '$err');
        });
  }

  ArtistStore? _store;

  /// Whether the artist went away. Without connection Firestore takes it off the list at once and
  /// answers only when the phone is online again: the page does not wait for that.
  Future<bool> _removed(ArtistStore store, String id) async {
    final done = Completer<bool>();
    void look() {
      if (store.state == LoadState.ok && store.byId(id) == null && !done.isCompleted) done.complete(true);
    }

    store.addListener(look);
    attempt(context, () => store.remove(id)).then((ok) {
      if (!done.isCompleted) done.complete(ok);
    });
    final ok = await done.future;
    store.removeListener(look);
    return ok;
  }

  Future<void> _remove(SavedArtist a) async {
    final ok = await confirmAction(
      context,
      title: 'Togliere ${a.nome}?',
      message: 'Sparisce dalle tue liste, anche nell’app web. La nota e il segnalibro andranno persi.',
      confirm: 'Togli',
      danger: true,
    );
    if (!ok || !mounted) return;
    _leaving = true;
    _noteSaved = null; // nothing left to save
    if (await _removed(_store!, a.id) && mounted) {
      say(context, '${a.nome} tolto dalle liste.');
      Navigator.of(context).pop();
    } else {
      _leaving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = _store = ArtistsScope.of(context);
    final a = store.byId(widget.artistId);
    if (a == null) {
      return Scaffold(
        appBar: const CnsAppBar(''),
        body: Center(
          child: Text(
            _leaving ? '' : 'Questo artista non è più nelle tue liste.',
            style: const TextStyle(color: CnsColors.textMuted),
          ),
        ),
      );
    }
    // The note follows Firebase (the web app may change it) unless it is being written
    if (_noteSaved == null || (!_noteFocus.hasFocus && _noteSaved != a.nota)) {
      _noteSaved = a.nota;
      if (_note.text != a.nota) _note.text = a.nota;
    }
    final discos = DiscographyScope.of(context);
    final entry = discos.ensure(a.id);
    final groups = entry.state == LoadState.ok ? groupReleases(entry.releases, a.nome) : const <ReleaseGroup>[];
    final queue = a.lista == Lists.recuperando && entry.state == LoadState.ok
        ? queueOf(groups, a.fatte, a.tipiRecupero)
        : null;

    final finished = queue?.finished == true && !a.fineTenuta;
    if (!finished) _prompted = false;
    if (ModalRoute.isCurrentOf(context) == true && finished && !_prompted) {
      _prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) showFinished(context, a.id);
      });
    }
    final news = NewsScope.of(context);
    final marks = a.fatte;
    final failed = entry.state == LoadState.error;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(61),
        child: ListenableBuilder(
          listenable: _scroll,
          builder: (_, _) => CnsAppBar(_scroll.hasClients && _scroll.offset > 160 ? a.nome : ''),
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async => discos.ensure(a.id, force: true),
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                sliver: SliverList.list(
                  children: [
                    _hero(a, visibleGroups(groups, marks), news.today, failed),
                    if (a.lista == Lists.recuperando) _bookmark(a, queue, failed),
                    if (!failed && a.lista != Lists.archivio) _preferences(a),
                    for (final item in news.comingSoon(artistId: a.id))
                      if (marks[newsKey(item, a.nome)]?.state != notMine) _coming(item, news.today),
                    if (!failed) _lists(a),
                  ],
                ),
              ),
              Discography(artist: a, groups: groups, queue: queue, now: widget.now),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList.list(
                  children: [
                    if (failed) ...[if (a.lista != Lists.archivio) _preferences(a), _lists(a)],
                    CompareIn(key: ValueKey('compare-${a.id}'), artist: a, now: widget.now),
                    RelatedArtists(artistId: a.id),
                    const SizedBox(height: 18),
                    const Text('NOTA', style: CnsText.eyebrow),
                    const SizedBox(height: 10),
                    Semantics(
                      label: 'Nota',
                      child: TextField(
                        controller: _note,
                        focusNode: _noteFocus,
                        maxLength: 500,
                        minLines: 2,
                        maxLines: 5,
                        style: CnsText.paragraph,
                        decoration: InputDecoration(
                          hintText: 'Ad esempio: aspetto il nuovo album',
                          hintStyle: CnsText.paragraph.copyWith(color: CnsColors.faint),
                          counterText: '',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    CnsButton(
                      'Togli dalle liste',
                      glyph: CnsGlyph.remove,
                      tone: ButtonTone.remove,
                      onPressed: () => _remove(a),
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

  Widget _hero(SavedArtist a, List<ReleaseGroup> visible, DateTime today, bool failed) {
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

  Widget _lists(SavedArtist a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      const Text('LISTA', style: CnsText.eyebrow),
      const SizedBox(height: 6),
      CnsSegments<String>(
        labels: Lists.labels,
        value: a.lista,
        onChanged: (value) => attempt(context, () => _store!.update(a.id, {'lista': value})),
      ),
    ],
  );

  Widget _coming(NewsItem n, DateTime today) {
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

  Widget _preferences(SavedArtist a) {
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
      attempt(context, () => _store!.update(a.id, {catchUp ? 'tipi_recupero' : 'tipi_avviso': next}));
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
                onChanged: (v) => attempt(context, () => _store!.update(a.id, {'auto_sposta': v})),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bookmark(SavedArtist a, BookmarkQueue? q, bool failed) {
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
                onTap: () => openTracks(context, a, g, widget.now),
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
                onPressed: () => _mark(a, mark(marks, g.key, listened, _now)),
              ),
              CnsButton(
                'Salta',
                glyph: CnsGlyph.skip,
                tone: ButtonTone.secondary,
                onPressed: () => _mark(a, mark(marks, g.key, skipped, _now)),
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
