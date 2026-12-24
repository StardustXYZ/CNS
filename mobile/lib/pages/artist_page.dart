import 'dart:async';

import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/release_labels.dart';
import '../data/discografia.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import 'artist_sections.dart';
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
                    ArtistHero(a: a, visible: visibleGroups(groups, marks), today: news.today, failed: failed),
                    if (a.lista == Lists.recuperando)
                      BookmarkCard(
                        a: a,
                        queue: queue,
                        failed: failed,
                        onMark: (marks) => _mark(a, marks),
                        now: widget.now,
                      ),
                    if (!failed && a.lista != Lists.archivio) KindPreferences(a: a),
                    for (final item in news.comingSoon(artistId: a.id))
                      if (marks[newsKey(item, a.nome)]?.state != notMine) ComingCard(n: item, today: news.today),
                    if (!failed) ListChoice(a: a),
                  ],
                ),
              ),
              Discography(artist: a, groups: groups, queue: queue, now: widget.now),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList.list(
                  children: [
                    if (failed) ...[if (a.lista != Lists.archivio) KindPreferences(a: a), ListChoice(a: a)],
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
}
