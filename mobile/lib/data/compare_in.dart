// "Compare in": the songs of an artist on other people's records. GitHub finds them at night
// (compare/{Deezer id}, the same for everybody); what a person decides about a song is in
// their own artist, "compare": {song key: {s, t}}. The same rules as web/compare.js.
import 'package:flutter/foundation.dart';

import 'segnalibro.dart' show Mark;

const mineChoice = 'c'; // "È suo": a song to confirm that was accepted
const notMineChoice = 'n'; // "Non è suo": hidden
const heardChoice = 'a'; // listened to (and so accepted)

typedef Choices = Map<String, Mark>;

Choices choicesFromJson(Object? value) {
  if (value is! Map) return {};
  final out = <String, Mark>{};
  value.forEach((key, raw) {
    if (key is! String || raw is! Map) return;
    final s = raw['s'], t = raw['t'];
    if (s != mineChoice && s != notMineChoice && s != heardChoice) return;
    out[key] = Mark(s as String, t is num ? t.toInt() : 0);
  });
  return out;
}

@immutable
class CompareSong {
  const CompareSong({
    required this.key,
    required this.sure,
    required this.title,
    this.artists = const [],
    this.record = '',
    this.recordId = '',
    this.date = '',
    this.cover = '',
    this.link = '',
  });

  final String key, title, record, recordId, date, cover, link;
  final bool sure;
  final List<String> artists;

  /// "Artista · Disco · 2019"; the record is left out when it has the name of the song.
  String get byline => [
    if (artists.isNotEmpty) artists.first,
    if (record.isNotEmpty && record != title) record,
    if (date.length >= 4) date.substring(0, 4),
  ].join(' · ');
}

/// The songs of GitHub's document, without the ones that cannot be used.
List<CompareSong> songsOf(Map<String, dynamic>? document) {
  final list = document?['canzoni'];
  if (list is! List) return const [];
  String text(Object? v) => v is String ? v : '';
  return [
    for (final s in list)
      if (s is Map && text(s['chiave']).isNotEmpty && text(s['titolo']).isNotEmpty)
        CompareSong(
          key: s['chiave'] as String,
          sure: s['stato'] == 'certa',
          title: s['titolo'] as String,
          artists: [
            if (s['artisti'] case final List names)
              for (final n in names)
                if (text(n).isNotEmpty) n as String,
          ],
          record: text(s['disco']),
          recordId: text(s['disco_id']),
          date: text(s['data']),
          cover: text(s['copertina']),
          link: text(s['link']),
        ),
  ];
}

/// A record found by name, to confirm as a whole.
class RecordToConfirm {
  RecordToConfirm(this.id, this.first) : songs = [first];

  final String id;
  final CompareSong first;
  final List<CompareSong> songs;

  String get title => first.record.isEmpty ? first.title : first.record;
}

class CompareView {
  const CompareView(this.shown, this.hidden, this.toConfirm, this.heard);

  final List<CompareSong> shown, hidden;
  final List<RecordToConfirm> toConfirm;
  final int heard;
}

/// What the page shows: the artist's songs, the records to confirm and the songs hidden.
CompareView splitSongs(List<CompareSong> songs, [Choices choices = const {}]) {
  final shown = <CompareSong>[], hidden = <CompareSong>[];
  final records = <String, RecordToConfirm>{};
  final sorted = [...songs]
    ..sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : a.title.compareTo(b.title);
    });
  for (final song in sorted) {
    final s = choices[song.key]?.state;
    if (s == notMineChoice) {
      hidden.add(song);
    } else if (s != null || song.sure) {
      shown.add(song);
    } else {
      final id = song.recordId.isNotEmpty ? song.recordId : '${song.record}|${song.artists.firstOrNull ?? ''}';
      final record = records[id];
      record == null ? records[id] = RecordToConfirm(id, song) : record.songs.add(song);
    }
  }
  final heard = shown.where((s) => choices[s.key]?.state == heardChoice).length;
  return CompareView(shown, hidden, records.values.toList(), heard);
}

/// A copy of the choices with the same one for all these songs.
Choices choose(Choices choices, Iterable<String> keys, String state, int now) => {
  ...choices,
  for (final key in keys) key: Mark(state, now),
};

/// A copy without the choice of one song: it goes back to what GitHub says of it.
Choices forget(Choices choices, String key) => {...choices}..remove(key);

/// Tick or untick "Ascoltata". A song that had been confirmed stays confirmed.
Choices toggleHeard(Choices choices, CompareSong song, int now) {
  if (choices[song.key]?.state != heardChoice) return choose(choices, [song.key], heardChoice, now);
  return song.sure ? forget(choices, song.key) : choose(choices, [song.key], mineChoice, now);
}
