import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/compare_in.dart';
import '../data/discografia.dart' show spotifySearchUrl;
import '../data/release_labels.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import 'account_pages.dart' show attempt;
import 'add_song.dart';
import 'list_pages.dart' show ArtistsScope;
import 'widgets.dart';

const _first = 8; // songs in view, the others under "Mostra le altre"

/// The section "Compare in" of the artist page, as in the web app (web/apparizioni.js).
class CompareIn extends StatefulWidget {
  const CompareIn({super.key, required this.artist, this.now});

  final SavedArtist artist;
  final int Function()? now;

  @override
  State<CompareIn> createState() => _CompareInState();
}

class _CompareInState extends State<CompareIn> {
  Future<Map<String, dynamic>?>? _document;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _document ??= ArtistsScope.of(context).compareIn(widget.artist.id);
  }

  Future<void> _save(Choices Function(Choices choices, int now) change) async {
    final store = ArtistsScope.of(context);
    final a = store.byId(widget.artist.id); // as it is now, not as it was when the menu was opened
    if (a == null) return;
    final now = widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch;
    await attempt(context, () => store.updateProgress(a, {'compare': change(a.compare, now)}));
  }

  Future<void> _menu(CompareSong s) async {
    final site = linkSite(s.link);
    final action = await showCnsSheet<String>(context, (sheet) {
      Widget option(String action, CnsGlyph glyph, String title, [String? hint]) => SheetOption(
        glyph,
        title,
        hint: hint,
        danger: action == 'hide' || action == 'drop',
        onTap: () => Navigator.pop(sheet, action),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(s.title, style: CnsText.state),
          Text([s.artists.join(', '), if (s.date.isNotEmpty) releaseDate(s.date)].join(' · '), style: CnsText.caption),
          const SizedBox(height: 10),
          option('spotify', CnsGlyph.external, 'Apri su Spotify'),
          if (site == 'deezer') option('link', CnsGlyph.external, 'Apri su Deezer'),
          if (site == 'altro') option('link', CnsGlyph.external, 'Apri il link'),
          const Divider(),
          if (s.added)
            option('drop', CnsGlyph.remove, 'Togli dall’elenco', 'L’hai aggiunta tu: puoi aggiungerla di nuovo')
          else
            option('hide', CnsGlyph.hidden, 'Non è suo', 'L’ha fatta un omonimo: la nascondo'),
        ],
      );
    });
    if (!mounted || action == null) return;
    if (action == 'hide') return _save((c, now) => choose(c, [s.key], notMineChoice, now));
    if (action == 'drop') return _save((c, _) => forget(c, s.key));
    await openLink(
      context,
      action == 'spotify' && site != 'spotify' ? spotifySearchUrl(s.artists.firstOrNull ?? widget.artist.nome, s.title) : s.link,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _document,
    builder: (context, snap) {
      final songs = withAdded(songsOf(snap.data), widget.artist.compare);
      final ready = snap.connectionState == ConnectionState.done && !snap.hasError;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const SizedBox(height: 10),
          const Text('Compare in', style: CnsText.state),
          if (snap.connectionState != ConnectionState.done)
            const Text('Carico le canzoni.', style: CnsText.subtitle)
          else if (snap.hasError) ...[
            const Text('Le canzoni non si sono caricate.', style: CnsText.subtitle),
            CnsButton(
              'Riprova',
              glyph: CnsGlyph.retry,
              tone: ButtonTone.secondary,
              compact: true,
              onPressed: () => setState(() {
                _document = ArtistsScope.of(context).compareIn(widget.artist.id);
              }),
            ),
          ] else if (songs.isEmpty && snap.data == null)
            const Text('Non ancora cercate: la ricerca gira di notte, qualche artista alla volta.', style: CnsText.subtitle)
          else if (songs.isEmpty)
            const Text('Nessuna canzone trovata sui dischi di altri.', style: CnsText.subtitle)
          else
            ..._lists(splitSongs(songs, widget.artist.compare)),
          if (ready)
            Disclosure(
              'Aggiungi una canzone',
              key: const ValueKey('aggiungi'),
              child: AddSong(artist: widget.artist, songs: songs, now: widget.now),
            ),
        ],
      );
    },
  );

  List<Widget> _lists(CompareView view) {
    final CompareView(:shown, :hidden, :toConfirm, :heard) = view;
    final rest = shown.skip(_first).toList();
    final count = shown.isEmpty ? '' : ': $heard di ${shown.length} ascoltate';
    return [
      Text('Canzoni di ${widget.artist.nome} sui dischi di altri$count.', style: CnsText.subtitle),
      if (toConfirm.isNotEmpty)
        Disclosure(
          'Da confermare: ${toConfirm.length} ${toConfirm.length == 1 ? 'disco' : 'dischi'}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              const Text('Trovati per nome: potrebbero essere di un omonimo.', style: CnsText.caption),
              for (final r in toConfirm) _record(r),
            ],
          ),
        ),
      for (final s in shown.take(_first)) _song(s),
      if (rest.isNotEmpty)
        Disclosure('Mostra le altre ${rest.length}', child: Column(children: [for (final s in rest) _song(s)])),
      if (hidden.isNotEmpty)
        Disclosure(
          'Nascoste perché non sue: ${hidden.length}',
          child: Column(
            children: [
              for (final s in hidden)
                Row(
                  spacing: 12,
                  children: [
                    Expanded(child: _texts(s.title, s.byline)),
                    CnsButton(
                      'Rimetti',
                      tone: ButtonTone.secondary,
                      compact: true,
                      onPressed: () => _save((c, _) => forget(c, s.key)),
                    ),
                  ],
                ),
            ],
          ),
        ),
    ];
  }

  Widget _texts(String title, String detail) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [Text(title, style: CnsText.button), if (detail.isNotEmpty) Text(detail, style: CnsText.caption)],
  );

  Widget _song(CompareSong s) {
    final heard = widget.artist.compare[s.key]?.state == heardChoice;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          ReleaseCover(url: s.cover, kind: 'featuring', size: 48),
          const SizedBox(width: 12),
          Expanded(child: _texts(s.title, s.byline)),
          IconButton(
            tooltip: 'Ascoltata: ${s.title}',
            isSelected: heard,
            icon: CnsIcon(CnsGlyph.check, size: 22, color: heard ? CnsColors.accent : CnsColors.faint),
            onPressed: () => _save((c, now) => toggleHeard(c, s, now)),
          ),
          IconButton(
            tooltip: 'Opzioni di ${s.title}',
            icon: const CnsIcon(CnsGlyph.more, size: 22, color: CnsColors.textMuted),
            onPressed: () => _menu(s),
          ),
        ],
      ),
    );
  }

  Widget _record(RecordToConfirm r) {
    final link = r.songs.map((s) => s.link).where(isWebLink).firstOrNull;
    final keys = [for (final s in r.songs) s.key];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CnsColors.surface,
        border: Border.all(color: CnsColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 12,
            children: [
              ReleaseCover(url: r.first.cover, kind: 'featuring', size: 48),
              Expanded(
                child: _texts(
                  r.title,
                  [
                    if (r.first.artists.isNotEmpty) r.first.artists.first,
                    if (r.first.date.length >= 4) r.first.date.substring(0, 4),
                  ].join(' · '),
                ),
              ),
              if (link != null)
                IconButton(
                  tooltip: 'Ascolta ${r.title} su Deezer',
                  icon: const CnsIcon(CnsGlyph.external, size: 20, color: CnsColors.textMuted),
                  onPressed: () => openLink(context, link),
                ),
            ],
          ),
          Text(r.songs.map((s) => s.title).join(', '), style: CnsText.caption),
          ActionPair(
            CnsButton(
              'È suo',
              glyph: CnsGlyph.check,
              tone: ButtonTone.secondary,
              compact: true,
              onPressed: () => _save((c, now) => choose(c, keys, mineChoice, now)),
            ),
            CnsButton(
              'Non è suo',
              glyph: CnsGlyph.hidden,
              tone: ButtonTone.secondary,
              compact: true,
              onPressed: () => _save((c, now) => choose(c, keys, notMineChoice, now)),
            ),
          ),
        ],
      ),
    );
  }
}
