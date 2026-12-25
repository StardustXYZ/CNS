import 'dart:async';

import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/ascolto.dart';
import '../data/discografia.dart' show Release;
import '../data/release_labels.dart';
import '../data/segnalibro.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'account_pages.dart' show attempt;
import 'artist_page.dart';
import 'bookmark.dart';
import 'list_pages.dart' show ArtistsScope;
import 'widgets.dart';

int _now() => DateTime.now().millisecondsSinceEpoch;

/// Puts a release in "Da ascoltare", or takes it away when it is there.
Future<void> toggleLater(BuildContext context, String artistId, String key, Release r, String kind, {int? now}) async {
  final store = ArtistsScope.of(context);
  final a = store.byId(artistId);
  if (a == null) return;
  final there = a.ascoltare.containsKey(key);
  final next = there ? ({...a.ascoltare}..remove(key)) : {...a.ascoltare, key: laterNote(r, kind, now ?? _now())};
  say(context, there ? 'Tolta da «Da ascoltare».' : 'Aggiunta a «Da ascoltare».');
  await attempt(context, () => store.updateProgress(a, {'ascoltare': next}));
}

/// "Voto e nota" of a release.
Future<void> editVote(BuildContext context, String artistId, String key, String title, {int? now}) async {
  final store = ArtistsScope.of(context);
  final (vote, note) = voteOf(store.byId(artistId), key);
  final answer = await showCnsSheet<(int, String)>(context, (_) => _VoteForm(title: title, vote: vote, note: note));
  final a = store.byId(artistId); // as it is now: the sheet may have been open for a while
  if (answer == null || a == null || !context.mounted) return;
  final next = withVote(a.voti, key, answer.$1, answer.$2, now ?? _now());
  await attempt(context, () => store.updateProgress(a, {'voti': next}));
}

class _VoteForm extends StatefulWidget {
  const _VoteForm({required this.title, required this.vote, required this.note});
  final String title, note;
  final int vote;

  @override
  State<_VoteForm> createState() => _VoteFormState();
}

class _VoteFormState extends State<_VoteForm> {
  late int _vote = widget.vote;
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      Text(widget.title, style: CnsText.state),
      CnsSegments<int>(
        labels: {0: 'No', for (var v = 1; v <= maxVote; v++) v: '$v'},
        value: _vote,
        onChanged: (v) => setState(() => _vote = v),
      ),
      Semantics(
        label: 'Nota',
        child: TextField(
          controller: _note,
          maxLength: maxNote,
          minLines: 2,
          maxLines: 5,
          style: CnsText.paragraph,
          decoration: InputDecoration(
            hintText: 'Cosa ne pensi (facoltativo)',
            hintStyle: CnsText.paragraph.copyWith(color: CnsColors.faint),
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
      ),
      CnsButton('Salva', glyph: CnsGlyph.check, onPressed: () => Navigator.pop(context, (_vote, _note.text))),
    ],
  );
}

/// The way to "Da ascoltare" in the lists; nothing when it is empty.
class LaterCard extends StatelessWidget {
  const LaterCard({super.key});

  @override
  Widget build(BuildContext context) {
    final count = laterOf(ArtistsScope.of(context).all).length;
    if (count == 0) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ListenLaterPage())),
          child: CnsCard(
            padding: 14,
            child: Row(
              spacing: 14,
              children: [
                const CnsIcon(CnsGlyph.records, size: 24, color: CnsColors.accent),
                const Expanded(child: Text('Da ascoltare', style: CnsText.toolbar)),
                Text(count == 1 ? '1 uscita' : '$count uscite', style: CnsText.detail),
                const CnsIcon(CnsGlyph.next, color: CnsColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The releases put aside, of any artist.
class ListenLaterPage extends StatefulWidget {
  const ListenLaterPage({super.key, this.now});
  final int Function()? now;

  @override
  State<ListenLaterPage> createState() => _ListenLaterPageState();
}

class _ListenLaterPageState extends State<ListenLaterPage> {
  Timer? _justDone;

  @override
  void dispose() {
    _justDone?.cancel();
    super.dispose();
  }

  /// The next row takes the place of the one just gone: a tap too close is a double tap.
  bool _doubleTap() {
    if (_justDone?.isActive ?? false) return true;
    _justDone = Timer(const Duration(milliseconds: 500), () {});
    return false;
  }

  Future<void> _remove(BuildContext context, LaterRelease r) async {
    if (_doubleTap()) return;
    final a = ArtistsScope.of(context).byId(r.artist.id);
    if (a == null) return;
    await attempt(
      context,
      () => ArtistsScope.of(context).updateProgress(a, {'ascoltare': {...a.ascoltare}..remove(r.key)}),
    );
  }

  Future<void> _heard(BuildContext context, LaterRelease r) async {
    if (_doubleTap()) return;
    final a = ArtistsScope.of(context).byId(r.artist.id);
    if (a == null) return;
    final marks = a.fatte;
    // In Recuperando it counts in the bookmark too, also when it had been skipped
    final counts = a.lista == Lists.recuperando && a.tipiRecupero.contains(r.kind);
    await saveBookmark(
      context,
      a,
      counts ? mark(marks, r.key, listened, widget.now?.call() ?? _now()) : marks,
      later: {...a.ascoltare}..remove(r.key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = laterOf(ArtistsScope.of(context).all);
    return Scaffold(
      appBar: const CnsAppBar('Da ascoltare'),
      body: SafeArea(
        top: false,
        child: list.isEmpty
            ? const Center(
                child: SingleChildScrollView(
                  child: PageStatus(
                    title: 'Niente da ascoltare',
                    detail: 'Dai tre puntini di un’uscita scegli «Ascolta più tardi»: la trovi qui.',
                    vinyl: Vinyl(label: CnsColors.surface2),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 32),
                children: [for (final r in list) _row(context, r)],
              ),
      ),
    );
  }

  Widget _row(BuildContext context, LaterRelease r) => Row(
    children: [
      Expanded(
        child: InkWell(
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: r.artist.id))),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              spacing: 12,
              children: [
                ReleaseCover(url: r.cover, kind: r.kind),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(r.title, style: CnsText.button),
                      Text(
                        [r.artist.nome, if (r.date.isNotEmpty) releaseDate(r.date, yearOnly: true)].join(' · '),
                        style: CnsText.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Ascoltata: ${r.title}',
        icon: const CnsIcon(CnsGlyph.check, size: 22, color: CnsColors.accent),
        onPressed: () => _heard(context, r),
      ),
      IconButton(
        tooltip: 'Togli ${r.title}',
        icon: const CnsIcon(CnsGlyph.remove, size: 20, color: CnsColors.textMuted),
        onPressed: () => _remove(context, r),
      ),
    ],
  );
}
