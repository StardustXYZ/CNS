// One mark per merged release in "fatte": a (listened), s (skipped) or n (namesake).
// The key is shared with the web app. Versions follow their original.
import 'deezer.dart' show normalize;
import 'discografia.dart';

const listened = 'a';
const skipped = 's';
const notMine = 'n';

/// What a discography to catch up holds by default: compilations are left out.
const defaultKinds = ['album', 'ep', 'single', 'featuring'];

/// One mark of the bookmark.
class Mark {
  const Mark(this.state, this.time);

  /// From Firestore; anything unexpected becomes null and is ignored.
  static Mark? fromJson(Object? value) {
    if (value is! Map) return null;
    final s = value['s'];
    final t = value['t'];
    if (s != listened && s != skipped && s != notMine) return null;
    return Mark(s as String, t is num ? t.toInt() : 0);
  }

  Map<String, dynamic> toJson() => {'s': state, 't': time};

  final String state;
  final int time; // milliseconds since 1970, as Date.now() in the web app
}

typedef Fatte = Map<String, Mark>;

/// The queue of an artist: the releases of the chosen kinds, oldest first, split in done and to do.
class BookmarkQueue {
  BookmarkQueue._(this.all, this.pending, this.listenedCount, this.skippedCount);

  final List<ReleaseGroup> all;
  final List<ReleaseGroup> pending;
  final int listenedCount;
  final int skippedCount;

  ReleaseGroup? get next => pending.isEmpty ? null : pending.first;
  int get total => all.length;
  bool get finished => all.isNotEmpty && pending.isEmpty;
  int get done => listenedCount + skippedCount;
  int get percent => total == 0 ? 0 : (done * 100 / total).round();
}

List<ReleaseGroup> visibleGroups(List<ReleaseGroup> groups, Fatte fatte) =>
    groups.where((g) => fatte[g.key]?.state != notMine).toList();

BookmarkQueue queueOf(List<ReleaseGroup> groups, [Fatte fatte = const {}, List<String> chosen = defaultKinds]) {
  if (fatte.keys.any((key) => key.codeUnits.any((c) => c >= 128))) {
    fatte = fatteFromJson(fatteToJson(fatte));
  }
  final all = arrange(visibleGroups(groups, fatte).where((g) => chosen.contains(g.kind)).toList(), oldestFirst: true);
  return BookmarkQueue._(
    all,
    all.where((g) => !fatte.containsKey(g.key)).toList(),
    all.where((g) => fatte[g.key]?.state == listened).length,
    all.where((g) => fatte[g.key]?.state == skipped).length,
  );
}

/// A copy of [fatte] with one release marked as listened (or skipped).
Fatte mark(Fatte fatte, String key, String state, int now) => {...fatte, key: Mark(state, now)};

/// "Arrivato qui": every release of the queue up to this one (included) counts as listened;
/// the ones already marked keep their state.
Fatte markUpTo(List<ReleaseGroup> queueAll, String key, Fatte fatte, int now) {
  final index = queueAll.indexWhere((g) => g.key == key);
  if (index == -1) return fatte;
  final result = {...fatte};
  for (var i = 0; i <= index; i++) {
    // In order, so "undo" goes back one at a time
    result.putIfAbsent(queueAll[i].key, () => Mark(listened, now + i));
  }
  return result;
}

/// A copy of [fatte] without the most recent mark, and that mark's key (or null).
(Fatte, String?) undoLast(Fatte fatte) {
  String? lastKey;
  for (final entry in fatte.entries) {
    if (entry.value.state == notMine) continue;
    if (lastKey == null || entry.value.time >= fatte[lastKey]!.time) lastKey = entry.key;
  }
  if (lastKey == null) return (fatte, null);
  return ({...fatte}..remove(lastKey), lastKey);
}

/// Undo the mark of one release ("non l'ho ancora ascoltato").
Fatte unmark(Fatte fatte, String key) => {...fatte}..remove(key);

/// [fatte] as Firestore stores it.
Map<String, dynamic> fatteToJson(Fatte fatte) => {for (final e in fatte.entries) e.key: e.value.toJson()};

// Leave arbitrary backup paths intact. Normalize the title of old release keys.
final _releaseKey = RegExp(r'^([a-z]+\|)([\p{L}\p{N} ]+)$', unicode: true);

String bookmarkKey(String key) {
  if (key.codeUnits.every((c) => c < 128)) return key;
  final m = _releaseKey.firstMatch(key);
  return m == null ? key : m[1]! + normalize(m[2]!);
}

String savedTrackKey(String key) => key.replaceFirstMapped(
    RegExp(r'^[\p{L}\p{N} ]+(?=#\d+$|$)', unicode: true), (m) => normalize(m[0]!));

/// [fatte] from Firestore (the web app writes the same map).
Fatte fatteFromJson(Object? value) {
  if (value is! Map) return {};
  final out = <String, Mark>{};
  value.forEach((key, raw) {
    final m = Mark.fromJson(raw);
    if (key is String && m != null) {
      final k = bookmarkKey(key);
      if (out[k] == null || m.time >= out[k]!.time) out[k] = m;
    }
  });
  return out;
}

// ------------------------------------------------------------------ free order: one tick per song

/// The songs ticked in each release, saved in the artist's document as "canzoni":
/// `{ <release key>: { <song key>: time } }`. When every song of a release is ticked, the
/// release is also marked as listened in "fatte", so the web app counts it too.
typedef Canzoni = Map<String, Map<String, int>>;

Canzoni canzoniFromJson(Object? value) {
  if (value is! Map) return {};
  final out = <String, Map<String, int>>{};
  value.forEach((release, songs) {
    if (release is! String || songs is! Map) return;
    final ticks = <String, int>{};
    songs.forEach((song, t) {
      if (song is String && t is num) ticks[savedTrackKey(song)] = t.toInt();
    });
    if (ticks.isNotEmpty) (out[bookmarkKey(release)] ??= {}).addAll(ticks);
  });
  return out;
}

/// Ticks or unticks one song. Ticking the last one marks the release as listened; unticking one
/// when they were all ticked takes the mark away. A release marked as a whole ("Ascoltato", with
/// some songs not ticked) stays listened.
(Canzoni, Fatte) toggleSong(
  Canzoni canzoni,
  Fatte fatte,
  String releaseKey,
  String songKey,
  List<String> allSongs,
  int now,
) {
  if (fatte[releaseKey]?.state == notMine) return (canzoni, fatte);
  final ticks = {...?canzoni[releaseKey]};
  final nextFatte = {...fatte};
  if (ticks.containsKey(songKey)) {
    final complete = allSongs.every(ticks.containsKey);
    ticks.remove(songKey);
    if (complete && nextFatte[releaseKey]?.state == listened) nextFatte.remove(releaseKey);
  } else {
    ticks[songKey] = now;
    if (allSongs.isNotEmpty && allSongs.every(ticks.containsKey)) nextFatte[releaseKey] = Mark(listened, now);
  }
  final next = {...canzoni};
  if (ticks.isEmpty) {
    next.remove(releaseKey);
  } else {
    next[releaseKey] = ticks;
  }
  return (next, nextFatte);
}
