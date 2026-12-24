import 'dart:async';

import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/deezer.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import 'account_pages.dart' show attempt;
import 'list_pages.dart';

/// "Aggiungi a Controllare / Recuperando": search Deezer by name, or paste an artist's link.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.lista});

  final String lista;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _delay = Duration(milliseconds: 350); // wait for a pause in typing before asking Deezer

  final _query = TextEditingController();
  Timer? _timer;
  int _seq = 0; // a slower older answer must not replace a newer one
  LoadState _state = LoadState.idle;
  List<DeezerArtist> _results = const [];
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _timer?.cancel();
    _seq++; // an answer still on its way is for the old text
    if (text.trim().isEmpty) {
      setState(() {
        _state = LoadState.idle;
        _results = const [];
      });
      return;
    }
    setState(() => _state = LoadState.loading);
    _timer = Timer(_delay, () => _search(text.trim()));
  }

  Future<void> _search(String query) async {
    final seq = ++_seq;
    final deezer = DeezerScope.of(context);
    try {
      var text = query;
      if (isShortLink(text)) text = await deezer.resolveLink(text);
      final id = artistIdFromLink(text);
      final results = id != null ? [await deezer.artist(id)] : await deezer.searchArtists(query);
      if (!mounted || seq != _seq) return;
      setState(() {
        _state = LoadState.ok;
        _results = results;
        _error = null;
      });
    } catch (err) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _state = LoadState.error;
        _results = const [];
        _error = 'Ricerca non riuscita: $err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final label = Lists.labels[widget.lista]!;
    return Scaffold(
      appBar: CnsAppBar('Aggiungi a $label'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Semantics(
            label: 'Cerca un artista su Deezer',
            child: TextField(
              controller: _query,
              autofocus: true,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              style: CnsText.field,
              onChanged: _changed,
              onSubmitted: (text) {
                _timer?.cancel();
                if (text.trim().isNotEmpty) _search(text.trim());
              },
              decoration: InputDecoration(
                constraints: const BoxConstraints(minHeight: 52),
                hintText: 'Nome o link di Deezer',
                enabledBorder: _border(CnsColors.border, 1),
                focusedBorder: _border(CnsColors.accent, 1.5),
                prefixIconConstraints: const BoxConstraints(minWidth: 44),
                prefixIcon: const Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: CnsIcon(CnsGlyph.search, size: 20, color: CnsColors.textMuted),
                ),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Cancella',
                        icon: const Icon(Icons.close, size: 20, color: CnsColors.textMuted),
                        onPressed: () {
                          _query.clear();
                          _changed('');
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
            child: Text(
              'Scrivi un nome, oppure incolla il link di un artista Deezer.',
              style: CnsText.caption.copyWith(color: CnsColors.faint),
            ),
          ),
          Semantics(
            liveRegion: true,
            child: switch (_state) {
              LoadState.idle => const SizedBox(),
              LoadState.loading => const Padding(
                padding: EdgeInsets.all(6),
                child: Text('Cerco su Deezer…', style: CnsText.label),
              ),
              LoadState.error => Text(_error ?? 'Ricerca non riuscita.', style: CnsText.problem),
              LoadState.ok when _results.isEmpty => const Padding(
                padding: EdgeInsets.all(6),
                child: Text('Nessun artista trovato.', style: CnsText.label),
              ),
              LoadState.ok => Column(
                children: [
                  for (final a in _results) _ResultTile(artist: a, lista: widget.lista, saved: store.byId(a.id)),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }

  static OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(26),
    borderSide: BorderSide(color: color, width: width),
  );
}

/// One search result: "Aggiungi", "Sposta qui" if it is in another list, or "Già in lista".
class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.artist, required this.lista, required this.saved});

  final DeezerArtist artist;
  final String lista;
  final SavedArtist? saved;

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final here = saved?.lista == lista;
    final albums = artist.albums == 1 ? '1 uscita' : '${artist.albums} uscite';
    final detail = saved != null
        ? 'Già in ${Lists.labels[saved!.lista] ?? saved!.lista}'
        : '${fansLabel(artist.fans)} · $albums';
    void add() => attempt(context, () => store.add(artist, lista));
    final action = here
        ? const Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              CnsIcon(CnsGlyph.check, size: 16, color: CnsColors.accent, stroke: 2.5),
              Text('In lista', style: CnsText.accentPill),
            ],
          )
        : saved != null
        ? CnsButton('Sposta qui', tone: ButtonTone.secondary, compact: true, onPressed: add)
        : CnsButton('Aggiungi', glyph: CnsGlyph.add, compact: true, onPressed: add);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          ArtistPhoto(url: artist.picture, name: artist.name),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(artist.name, style: CnsText.choice),
                Text(detail, style: CnsText.caption),
              ],
            ),
          ),
          action,
        ],
      ),
    );
  }
}
