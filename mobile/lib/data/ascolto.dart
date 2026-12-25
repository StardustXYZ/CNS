// What a person notes about single releases, in the artist's document (the same rules as web/ascolto.js):
// "ascoltare": {release key: {t, titolo, tipo, data, copertina, link}}, to listen to later;
// "voti": {release key: {v, nota, t}}, a vote from 1 to 5 and a note.
import 'artists.dart';
import 'discografia.dart' show Release, kinds;
import 'segnalibro.dart' show listened, notMine;

/// Release key -> what is saved about it.
typedef Notes = Map<String, Map<String, dynamic>>;

Notes notesFromJson(Object? value) => {
  if (value is Map)
    for (final MapEntry(:key, value: raw) in value.entries)
      if (key is String && raw is Map) key: Map<String, dynamic>.from(raw),
};

String _text(Object? v) => v is String ? v : '';
int _time(Object? v) => v is num ? v.toInt() : 0;

/// A release to listen to later. It keeps title and cover, so the list opens without Deezer.
class LaterRelease {
  LaterRelease(this.artist, this.key, Map<String, dynamic> d)
    : title = _text(d['titolo']),
      kind = kinds.containsKey(d['tipo']) ? d['tipo'] as String : 'album',
      date = _text(d['data']),
      cover = _text(d['copertina']),
      link = _text(d['link']),
      time = _time(d['t']);

  final SavedArtist artist;
  final String key, title, kind, date, cover, link;
  final int time;
}

/// "Da ascoltare": the releases of all the artists, the last added first. What was listened to in
/// the meantime, or turned out to be of a namesake, is left out.
List<LaterRelease> laterOf(Iterable<SavedArtist> artists) {
  final out = <LaterRelease>[];
  for (final a in artists) {
    final notes = a.ascoltare;
    if (notes.isEmpty) continue;
    final marks = a.fatte;
    for (final MapEntry(:key, :value) in notes.entries) {
      final state = marks[key]?.state;
      final item = LaterRelease(a, key, value);
      if (item.title.isNotEmpty && state != listened && state != notMine) out.add(item);
    }
  }
  return out..sort((a, b) => b.time != a.time ? b.time.compareTo(a.time) : a.title.compareTo(b.title));
}

Map<String, dynamic> laterNote(Release r, String kind, int now) => {
  't': now, 'titolo': r.title, 'tipo': kind, 'data': r.date, 'copertina': r.cover, 'link': r.link, //
};

const maxVote = 5;
const maxNote = 500;

/// The vote (0: none) and the note of a release.
(int, String) voteOf(SavedArtist? a, String key) {
  final d = a?.voti[key];
  final v = d?['v'];
  return (v is int && v >= 1 && v <= maxVote ? v : 0, _text(d?['nota']));
}

/// A copy with this vote and note; without either, the release is taken away.
Notes withVote(Notes votes, String key, int vote, String note, int now) {
  final text = note.trim();
  return {
    ...votes,
    if (vote > 0 || text.isNotEmpty) key: {'v': vote, 'nota': text, 't': now},
  }..removeWhere((k, _) => k == key && vote == 0 && text.isEmpty);
}
