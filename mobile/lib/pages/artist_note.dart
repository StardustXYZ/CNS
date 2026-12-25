import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import 'list_pages.dart' show ArtistsScope;

/// The note of an artist: saved when leaving the box or the page, and only when it changed.
class ArtistNote extends StatefulWidget {
  const ArtistNote({super.key, required this.artist});
  final SavedArtist artist;

  @override
  State<ArtistNote> createState() => _ArtistNoteState();
}

class _ArtistNoteState extends State<ArtistNote> with AutomaticKeepAliveClientMixin {
  late String _saved = widget.artist.nota; // the note as it is in Firebase
  late final _text = TextEditingController(text: _saved);
  final _focus = FocusNode();
  late ArtistStore _store;

  @override
  bool get wantKeepAlive => true; // scrolled away, what is being written stays

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save(); // as the web app: when leaving the box
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = ArtistsScope.of(context);
  }

  @override
  void didUpdateWidget(ArtistNote old) {
    super.didUpdateWidget(old);
    // The note follows Firebase (the web app may change it) unless it is being written
    final nota = widget.artist.nota;
    if (_focus.hasFocus || _saved == nota) return;
    _saved = nota;
    if (_text.text != nota) _text.text = nota;
  }

  @override
  void dispose() {
    if (_store.byId(widget.artist.id) != null) _save(quiet: true); // removed: nothing left to save
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save({bool quiet = false}) {
    final text = _text.text.trim();
    if (text == _saved) return;
    _saved = text;
    _store
        .update(widget.artist.id, {'nota': text})
        .then((_) {
          if (!quiet && mounted) say(context, 'Nota salvata.');
        })
        .catchError((Object err) {
          if (!quiet && mounted) say(context, '$err');
        });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const Text('NOTA', style: CnsText.eyebrow),
        const SizedBox(height: 10),
        Semantics(
          label: 'Nota',
          child: TextField(
            controller: _text,
            focusNode: _focus,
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
      ],
    );
  }
}
