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

/// "Aggiungi una canzone" of "Compare in": a song GitHub did not find, from its Deezer link.
class AddSong extends StatefulWidget {
  const AddSong({super.key, required this.artist, required this.songs, this.now});

  final SavedArtist artist;
  final List<CompareSong> songs; // the ones already there
  final int Function()? now;

  @override
  State<AddSong> createState() => _AddSongState();
}

class _AddSongState extends State<AddSong> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _link.dispose();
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
      problem = await _find(_link.text.trim());
    } on DeezerError catch (err) {
      problem = err.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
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
    final present = widget.songs.where((s) => s.key == key || trackIdFromLink(s.link) == id).firstOrNull;
    if (present != null && splitSongs([present], widget.artist.compare).shown.isNotEmpty) {
      return 'C’è già: ${present.title}.';
    }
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
    final store = ArtistsScope.of(context);
    final a = store.byId(widget.artist.id); // as it is now: the question may have been open for a while
    if (a == null) return null;
    final now = widget.now?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final next = present == null
        ? {...a.compare, key: Choice(mineChoice, now, song)}
        : choose(a.compare, [present.key], mineChoice, now);
    _link.clear();
    // Without connection the answer comes later: the box does not wait for it
    attempt(context, () => store.updateProgress(a, {'compare': next}));
    say(context, 'Aggiunta: ${song['titolo']}.');
    return null;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text(
        'Manca una canzone di ${widget.artist.nome} sul disco di un altro? Incolla il suo link di Deezer.',
        style: CnsText.caption,
      ),
      Semantics(
        label: 'Link della canzone su Deezer',
        child: TextField(
          controller: _link,
          autocorrect: false,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          style: CnsText.field,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            hintText: 'https://www.deezer.com/track/…',
            hintStyle: CnsText.paragraph.copyWith(color: CnsColors.faint),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
      ),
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
