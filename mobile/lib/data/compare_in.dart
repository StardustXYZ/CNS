// "Compare in": the songs of an artist on other people's records. GitHub finds them at night
// (compare/{Deezer id}, the same for everybody); what a person decides about a song is in
// their own artist, "compare": {song key: {s, t}}. A song added by hand is kept whole in its own
// choice ("canzone", with the names of GitHub's document). The same rules as web/compare.js.
import 'package:flutter/foundation.dart';

import 'deezer.dart' show isWebLink, normalize, trackIdFromLink;
import 'discografia.dart' show baseTitle;
import 'segnalibro.dart' show Mark;

const mineChoice = 'c'; // "È suo": a song to confirm that was accepted
const notMineChoice = 'n'; // "Non è suo": hidden
const heardChoice = 'a'; // listened to (and so accepted)

/// What was decided about a song and, when it was added by hand, the song itself.
class Choice extends Mark {
  const Choice(super.state, super.time, [this.song]);

  final Map<String, dynamic>? song;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'canzone': ?song};
}

typedef Choices = Map<String, Choice>;

Choices choicesFromJson(Object? value) {
  if (value is! Map) return {};
  final out = <String, Choice>{};
  value.forEach((key, raw) {
    if (key is! String || raw is! Map) return;
    final s = raw['s'], t = raw['t'];
    if (s != mineChoice && s != notMineChoice && s != heardChoice) return;
    final song = raw['canzone'];
    out[key] = Choice(s as String, t is num ? t.toInt() : 0, song is Map ? Map<String, dynamic>.from(song) : null);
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
    this.added = false,
  });

  final String key, title, record, recordId, date, cover, link;
  final bool sure;
  final bool added; // by hand, and GitHub has not found it
  final List<String> artists;

  /// "Artista · Disco · 2019"; the record is left out when it has the name of the song.
  String get byline => [
    if (artists.isNotEmpty) artists.first,
    if (record.isNotEmpty && record != title) record,
    if (date.length >= 4) date.substring(0, 4),
  ].join(' · ');
}

/// The songs of GitHub's document, without the ones that cannot be used.
List<CompareSong> songsOf(Map<String, dynamic>? document, {bool added = false}) {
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
          added: added,
        ),
  ];
}

/// What is saved for a song of Deezer added by hand ([track] as Deezer gives it): its key and its data.
(String, Map<String, dynamic>) addedSong(Map<String, dynamic> track) {
  String text(Object? v) => v is String ? v : '';
  Map<dynamic, dynamic> map(Object? v) => v is Map ? v : const {};
  final album = map(track['album']);
  final people = [track['artist'], if (track['contributors'] case final List others) ...others];
  final names = {for (final p in people) text(map(p)['name'])}..remove('');
  final title = text(track['title']), key = normalize(baseTitle(title));
  String first(Object? a, Object? b) => text(a).isNotEmpty ? text(a) : text(b);
  return (
    key.isEmpty ? 'deezer ${track['id']}' : key,
    {
      'titolo': title,
      'artisti': [...names],
      'disco': text(album['title']),
      'disco_id': album['id'] == null ? '' : '${album['id']}',
      'data': first(track['release_date'], album['release_date']),
      'copertina': first(album['cover_big'], album['cover']),
      'link': first(track['link'], 'https://www.deezer.com/track/${track['id']}'),
    },
  );
}

/// What is saved for a song Deezer does not have, written by hand: its key and its data. [by] is
/// who made the record: without it the song is only of [artist].
(String, Map<String, dynamic>) writtenSong({
  required String title,
  required String artist,
  String by = '',
  String link = '',
}) {
  final name = title.trim(), other = by.trim(), key = normalize(baseTitle(name));
  return (
    key.isEmpty ? 'a mano ${name.runes.join('-')}' : key, // a title made only of symbols
    {
      'titolo': name,
      'artisti': [if (other.isNotEmpty && normalize(other) != normalize(artist)) other, artist],
      'disco': '',
      'disco_id': '',
      'data': '',
      'copertina': '',
      'link': link.trim(),
    },
  );
}

/// The site a song's link belongs to: "deezer", "spotify", "altro", or "" when it is not a web address.
String linkSite(String link) {
  if (!isWebLink(link)) return '';
  final host = Uri.parse(link.trim()).host.toLowerCase();
  bool on(String site) => host == site || host.endsWith('.$site');
  if (on('deezer.com') || on('deezer.page.link')) return 'deezer';
  return on('spotify.com') || on('spotify.link') ? 'spotify' : 'altro';
}

/// GitHub's songs and the ones added by hand, except those GitHub has found too.
List<CompareSong> withAdded(List<CompareSong> songs, [Choices choices = const {}]) {
  final keys = {for (final s in songs) s.key};
  final tracks = {for (final s in songs) ?trackIdFromLink(s.link)};
  final added = songsOf({
    'canzoni': [
      for (final MapEntry(:key, :value) in choices.entries)
        if (value.song != null) {...value.song!, 'chiave': key},
    ],
  }, added: true);
  return [
    ...songs,
    for (final s in added)
      if (!keys.contains(s.key) && !tracks.contains(trackIdFromLink(s.link))) s,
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

/// A copy of the choices with the same one for all these songs (what was added by hand stays).
Choices choose(Choices choices, Iterable<String> keys, String state, int now) => {
  ...choices,
  for (final key in keys) key: Choice(state, now, choices[key]?.song),
};

/// A copy without the choice of one song: it goes back to what GitHub says of it.
Choices forget(Choices choices, String key) => {...choices}..remove(key);

/// Tick or untick "Ascoltata". A song that had been confirmed stays confirmed.
Choices toggleHeard(Choices choices, CompareSong song, int now) {
  if (choices[song.key]?.state != heardChoice) return choose(choices, [song.key], heardChoice, now);
  return song.sure ? forget(choices, song.key) : choose(choices, [song.key], mineChoice, now);
}
