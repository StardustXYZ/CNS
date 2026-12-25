import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/compare_in.dart';
import '../data/deezer.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import 'account_pages.dart' show attempt;
import 'list_pages.dart' show ArtistsScope, DeezerScope;

/// "Aggiungi una canzone" of "Compare in": a song GitHub did not find, from its Deezer link
/// or, when Deezer does not have it, written by hand.
class AddSong extends StatefulWidget {
  const AddSong({super.key, required this.artist, required this.songs, this.now});

  final SavedArtist artist;
  final List<CompareSong> songs; // the ones already there
  final int Function()? now;

  @override
  State<AddSong> createState() => _AddSongState();
}

enum _Way { link, hand }

class _AddSongState extends State<AddSong> {
  final _link = TextEditingController();
  final _title = TextEditingController();
  final _by = TextEditingController();
  final _address = TextEditingController();
  _Way _way = _Way.link;
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    for (final box in [_link, _title, _by, _address]) {
      box.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      problem = _way == _Way.link ? await _find(_link.text.trim()) : _write();
    } on DeezerError catch (err) {
      problem = err.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  /// Saves the song written by hand; what is wrong, or null.
  String? _write() {
    final title = _title.text.trim(), link = _address.text.trim();
    if (title.isEmpty) return 'Scrivi il titolo della canzone.';
    if (link.isNotEmpty && !isWebLink(link)) return 'Il link deve cominciare con https://.';
    final (key, song) = writtenSong(title: title, artist: widget.artist.nome, by: _by.text, link: link);
    return _save(key, song);
  }

  CompareSong? _present(String key, String? trackId) =>
      widget.songs.where((s) => s.key == key || (trackId != null && trackIdFromLink(s.link) == trackId)).firstOrNull;

  String? _already(CompareSong? present) =>
      present != null && splitSongs([present], widget.artist.compare).shown.isNotEmpty
      ? 'C’è già: ${present.title}.'
      : null;

  /// Saves the song in the artist; what went wrong, or null.
  String? _save(String key, Map<String, dynamic> song) {
    final present = _present(key, trackIdFromLink(song['link'] as String));
    if (_already(present) case final problem?) return problem;
    final store = ArtistsScope.of(context);
    final a = store.byId(widget.artist.id); // as it is now: the question may have been open for a while
    if (a == null) return null;
    final now = widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final next = present == null
        ? {...a.compare, key: Choice(mineChoice, now, song)}
        : choose(a.compare, [present.key], mineChoice, now);
    for (final box in [_link, _title, _by, _address]) {
      box.clear();
    }
    // Without connection the answer comes later: the box does not wait for it
    attempt(context, () => store.updateProgress(a, {'compare': next}));
    say(context, 'Aggiunta: ${song['titolo']}.');
    return null;
  }

  /// Looks for the song and saves it; what went wrong, or null.
  Future<String?> _find(String text) async {
    final deezer = DeezerScope.of(context);
    if (text.isEmpty) return 'Incolla il link di una canzone di Deezer.';
    final id = trackIdFromLink(isShortLink(text) ? await deezer.resolveLink(text) : text);
    if (id == null) return 'Questo non è il link di una canzone di Deezer.';
    final track = await deezer.track(id);
    if (!mounted) return null;

    final (key, song) = addedSong(track);
    if (_already(_present(key, id)) case final problem?) return problem;
    final people = [track['artist'], if (track['contributors'] case final List others) ...others];
    if (!people.any((p) => p is Map && '${p['id']}' == widget.artist.id)) {
      final names = (song['artisti'] as List).join(', ');
      final ok = await confirmAction(
        context,
        title: 'Aggiungerla lo stesso?',
        message: 'Deezer non indica ${widget.artist.nome} tra gli artisti di “${song['titolo']}” ($names).',
        confirm: 'Aggiungi',
      );
      if (!ok || !mounted) return null;
    }
    return _save(key, song);
  }

  Widget _box(
    TextEditingController controller,
    String label,
    String hint, {
    bool address = false,
    bool last = false,
    int? max,
  }) => Semantics(
    label: label,
    child: TextField(
      controller: controller,
      autocorrect: false,
      maxLength: max,
      keyboardType: address ? TextInputType.url : TextInputType.text,
      textCapitalization: address ? TextCapitalization.none : TextCapitalization.words,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      style: CnsText.field,
      onSubmitted: last ? (_) => _add() : null,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: CnsText.paragraph.copyWith(color: CnsColors.faint),
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      CnsSegments<_Way>(
        labels: const {_Way.link: 'Link di Deezer', _Way.hand: 'Scritta a mano'},
        value: _way,
        onChanged: _busy
            ? null
            : (way) => setState(() {
                _way = way;
                _problem = null;
              }),
      ),
      Text(
        _way == _Way.link
            ? 'Manca una canzone di ${widget.artist.nome} sul disco di un altro? Incolla il suo link di Deezer.'
            : 'Per una canzone di ${widget.artist.nome} che su Deezer non c’è. Basta il titolo.',
        style: CnsText.caption,
      ),
      if (_way == _Way.link)
        _box(_link, 'Link della canzone su Deezer', 'https://www.deezer.com/track/…', address: true, last: true)
      else ...[
        _box(_title, 'Titolo della canzone', 'Titolo', max: 200),
        _box(_by, 'Di chi è il disco, facoltativo', 'Di chi è il disco (facoltativo)', max: 200),
        _box(_address, 'Link, facoltativo', 'Link, ad esempio di Spotify (facoltativo)', address: true, last: true, max: 500),
      ],
      if (_problem case final problem?)
        Semantics(
          liveRegion: true,
          child: Text(problem, style: CnsText.caption.copyWith(color: CnsColors.red)),
        ),
      CnsButton(
        _busy ? 'Cerco su Deezer…' : 'Aggiungi',
        glyph: CnsGlyph.add,
        tone: ButtonTone.secondary,
        compact: true,
        onPressed: _busy ? null : _add,
      ),
    ],
  );
}
