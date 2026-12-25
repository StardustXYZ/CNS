import 'dart:async';

import 'package:cns/data/account.dart';
import 'package:cns/data/artists.dart';
import 'package:cns/data/backup.dart';
import 'package:cns/data/deezer.dart';
import 'package:cns/data/discografia.dart';
import 'package:cns/data/discography_store.dart';
import 'package:cns/data/news.dart';
import 'package:cns/data/notifications.dart';
import 'package:cns/main.dart';

import 'copia_test.dart' show FakeFiles;
import 'fake_account.dart';

/// Firestore's artists in memory (the documents as maps), with the live updates of snapshots().
class FakeArtistsBackend implements ArtistsBackend {
  final docs = <String, Map<String, Map<String, dynamic>>>{}; // uid -> id -> document
  final _changes = StreamController<String>.broadcast();
  @override
  bool synced = true;
  int writes = 0;
  bool offline = false;
  Completer<void>? loading;
  Completer<void>? ack; // Firestore offline: the change is seen at once, the answer does not come

  List<SavedArtist> _list(String uid) => [for (final e in (docs[uid] ?? {}).entries) SavedArtist.fromMap(e.key, e.value)];

  /// The artist as the app reads it.
  SavedArtist? saved(String uid, String id) {
    final d = docs[uid]?[id];
    return d == null ? null : SavedArtist.fromMap(id, d);
  }

  void put(String uid, String id, Map<String, dynamic> doc) => (docs[uid] ??= {})[id] = doc;

  @override
  Stream<List<SavedArtist>> watch(String uid) async* {
    if (loading != null) await loading!.future;
    if (offline) throw Exception('offline');
    yield _list(uid);
    yield* _changes.stream.where((u) => u == uid).map(_list);
  }

  @override
  Future<void> add(String uid, List<DeezerArtist> artists, String lista) async {
    writes++;
    for (final a in artists) {
      put(uid, a.id, {'nome': a.name, 'lista': lista, 'foto': a.picture, 'fan': a.fans, 'link': a.link, 'nota': ''});
    }
    _changes.add(uid);
  }

  final compare = <String, Map<String, dynamic>>{}; // artist id -> GitHub's document
  bool compareDown = false;

  @override
  Future<Map<String, dynamic>?> compareIn(String id) async {
    if (compareDown) throw Exception('offline');
    return compare[id];
  }

  @override
  Future<void> move(String uid, String id, String lista) => update(uid, id, {'lista': lista});

  @override
  Future<void> update(String uid, String id, Map<String, dynamic> fields,
      {Map<List<String>, Object?> changes = const {}}) async {
    writes++;
    final doc = {...docs[uid]![id]!, ...fields};
    for (final e in changes.entries) {
      var map = doc;
      for (final key in e.key.take(e.key.length - 1)) {
        final child = Map<String, dynamic>.from(map[key] as Map? ?? {});
        map[key] = child;
        map = child;
      }
      if (e.value == null) {
        map.remove(e.key.last);
      } else {
        map[e.key.last] = e.value;
      }
    }
    docs[uid]![id] = doc;
    _changes.add(uid);
  }

  @override
  Future<void> remove(String uid, String id) async {
    writes++;
    docs[uid]?.remove(id);
    _changes.add(uid);
    if (ack != null) await ack!.future;
  }
}

DeezerArtist deezerArtist(String id, String name, {int fans = 1000}) =>
    DeezerArtist(id: id, name: name, fans: fans, albums: 10, link: 'https://www.deezer.com/artist/$id');

int _release = 1000;
Release release(String title, String date, [String type = 'single']) =>
    Release.fromApi({'id': _release++, 'title': title, 'release_date': date, 'record_type': type});

/// Deezer with a few artists, their discographies and the public profiles you give it; no network.
class FakeDeezer implements DeezerApi {
  final catalogue = [
    deezerArtist('27', 'Daft Punk', fans: 4000000),
    deezerArtist('15741', 'Amy Lee', fans: 300000),
    deezerArtist('99', 'Amy Leeds', fans: 50),
    deezerArtist('13', 'Eminem', fans: 9000000),
    deezerArtist('4050205', 'Ava Max', fans: 2000000),
  ];
  final profiles = <String, List<DeezerArtist>>{};
  final discographies = <String, List<Release>>{};
  final trackLists = <String, List<Track>>{}; // release id -> songs
  final similar = <String, List<DeezerArtist>>{};
  final songs = <String, Map<String, dynamic>>{}; // track id -> as Deezer gives it
  final shortLinks = <String, String>{};
  final searches = <String>[];
  final discographyCalls = <String>[];
  bool down = false;
  String? failsAt; // the search of this name fails
  final slow = <String, Completer<void>>{}; // searches that answer only when completed

  @override
  Future<List<DeezerArtist>> searchArtists(String query, {int limit = 15}) async {
    searches.add(query);
    await slow[query]?.future;
    if (query == failsAt) throw const DeezerError('Deezer non raggiungibile: controlla la connessione.');
    final q = normalize(query);
    return rankArtists(
        query, catalogue.where((a) => normalize(a.name).contains(q) || q.contains(normalize(a.name))).toList());
  }

  @override
  Future<DeezerArtist> artist(String id) async =>
      catalogue.firstWhere((a) => a.id == id, orElse: () => throw const DeezerError('Non trovato su Deezer.'));

  @override
  Future<List<DeezerArtist>> profileArtists(String profileId) async {
    final found = profiles[profileId];
    if (found == null) throw const DeezerError('Non trovato su Deezer.');
    return found;
  }

  @override
  Future<String> resolveLink(String link) async =>
      shortLinks[link] ?? 'https://www.deezer.com/it/profile/2529?utm=share';

  @override
  Future<Map<String, dynamic>> track(String id) async =>
      songs[id] ?? (throw const DeezerError('Non trovato su Deezer.'));

  @override
  Future<List<String>> topTitles(String artistId) async => ['Brano $artistId'];

  @override
  Future<List<Track>> tracks(String releaseId) async => trackLists[releaseId] ?? const [];

  @override
  Future<List<DeezerArtist>> related(String artistId) async => similar[artistId] ?? const [];

  @override
  Future<List<Release>> discography(String artistId) async {
    discographyCalls.add(artistId);
    if (down) throw const DeezerError('Deezer non raggiungibile: controlla la connessione.');
    return discographies[artistId] ?? const [];
  }
}

/// Novità and In arrivo in memory, with live updates.
class FakeNewsBackend implements NewsBackend {
  DateTime? lastCheck;
  @override
  Stream<DateTime?> watchLastCheck() => Stream.value(lastCheck);
  bool offline = false;
  @override
  bool synced = true;
  final novita = <String, List<NewsItem>>{};
  final anteprime = <String, List<NewsItem>>{};
  final _changes = StreamController<String>.broadcast();

  void publish(String uid) => _changes.add(uid);

  @override
  Stream<List<NewsItem>> watchNovita(String uid) async* {
    if (offline) throw Exception('offline');
    yield [...?novita[uid]];
    yield* _changes.stream.where((u) => u == uid).map((_) => [...?novita[uid]]);
  }

  @override
  Stream<List<NewsItem>> watchAnteprime(String uid) async* {
    yield [...?anteprime[uid]];
    yield* _changes.stream.where((u) => u == uid).map((_) => [...?anteprime[uid]]);
  }

  @override
  Future<void> removeNovita(String uid, List<String> ids) async {
    novita[uid]?.removeWhere((n) => ids.contains(n.id));
    _changes.add(uid);
  }
}

/// The settings and the restore in memory; the restored artists go into the fake artists.
class FakeBackupBackend implements BackupBackend {
  FakeBackupBackend(this.artists);

  final FakeArtistsBackend artists;
  final settings = <String, Map<String, dynamic>>{};
  Completer<void>? ack; // Firestore offline: the answer does not come
  final restored = <(String, Map<String, dynamic>)>[];

  @override
  Future<Map<String, dynamic>> readSettings(String uid) async => {...?settings[uid]};

  @override
  Future<void> restoreArtists(String uid, List<(String, Map<String, dynamic>)> list) async {
    restored.addAll(list);
    for (final (id, fields) in list) {
      artists.put(uid, id, fields);
    }
    artists._changes.add(uid);
    await ack?.future;
  }

  @override
  Future<void> saveSettings(String uid, Map<String, dynamic> fields) async {
    settings[uid] = {...?settings[uid], ...fields};
    await ack?.future;
  }
}

/// Firebase Messaging on a phone, in memory.
class FakePush implements PushBackend {
  bool revoked = false;

  @override
  Future<void> revoke() async {
    revoked = true;
    currentToken = null;
  }

  bool allowed = false; // what Android answers to the request
  bool granted = false; // already granted
  String? currentToken = 'token-1';
  final refresh = StreamController<String>.broadcast();
  final asked = <String>[];

  @override
  Future<bool> requestPermission() async {
    asked.add('permesso');
    granted = granted || allowed;
    return granted;
  }

  @override
  Future<bool> hasPermission() async => granted;

  int tokenFailures = 0; // how many times getToken fails before answering

  @override
  Future<String?> token() async {
    if (tokenFailures > 0) {
      tokenFailures--;
      throw Exception('java.io.IOException: SERVICE_NOT_AVAILABLE');
    }
    return currentToken;
  }

  @override
  Stream<String> tokenRefresh() => refresh.stream;

  final messages = StreamController<String>.broadcast();

  @override
  Stream<String> foreground() => messages.stream;

  @override
  Future<Uri?> initialLink() async => null;

  @override
  Stream<Uri> openedLinks() => const Stream.empty();
}

/// utenti/{uid}/telefoni in memory: uid -> phone -> token.
class FakePhones implements PhonesBackend {
  final phones = <String, Map<String, String>>{};
  bool refuse = false; // as Firestore with rules that say no
  final alertsOn = <String, Set<Alert>>{};

  @override
  Future<Set<Alert>> alerts(String uid) async => {...?alertsOn[uid]};

  @override
  Future<void> saveAlert(String uid, Alert alert, bool on) async {
    if (refuse) throw Exception('[cloud_firestore/permission-denied]');
    final mine = alertsOn[uid] ??= {};
    on ? mine.add(alert) : mine.remove(alert);
  }

  @override
  Future<bool> hasPhone(String uid, String phone) async =>
      pending == null ? phones[uid]?.containsKey(phone) ?? false : await pending!.future;

  Completer<bool>? pending;
  Completer<void>? saving;
  Completer<void>? removing;

  @override
  Future<void> savePhone(String uid, String phone, String token) async {
    if (refuse) throw Exception('[cloud_firestore/permission-denied] The caller does not have permission.');
    if (saving != null) await saving!.future;
    (phones[uid] ??= {})[phone] = token;
  }

  @override
  Future<void> removePhone(String uid, String phone) async {
    if (removing != null) await removing!.future;
    if (refuse) throw Exception('offline');
    phones[uid]?.remove(phone);
  }
}

/// The whole app with fakes: account, artists, Deezer and the copy of the discographies.
class TestApp {
  TestApp() {
    account = AccountStore(accountBackend, admitted);
    artists = ArtistStore(account, artistsBackend);
    discos = DiscographyStore(deezer, cache, now: () => clock);
    news = NewsStore(account, newsBackend, seen, now: () => clock);
    backupBackend = FakeBackupBackend(artistsBackend);
    backup = BackupService(account, artists, news, backupBackend, files, now: () => clock);
    notifications = NotificationStore(account, phones, push, phoneId: () async => 'telefono-di-prova');
  }

  final accountBackend = FakeBackend();
  final admitted = MemoryAdmittedStore();
  final artistsBackend = FakeArtistsBackend();
  final deezer = FakeDeezer();
  final cache = MemoryDiscoCache();
  final newsBackend = FakeNewsBackend();
  final seen = MemorySeenStore();
  DateTime clock = DateTime(2026, 11, 15, 16);
  late final AccountStore account;
  late final ArtistStore artists;
  late final DiscographyStore discos;
  late final NewsStore news;
  late final FakeBackupBackend backupBackend;
  late final BackupService backup;
  final files = FakeFiles();
  final push = FakePush();
  final phones = FakePhones();
  late final NotificationStore notifications;

  CnsApp get widget => CnsApp(
        account: account,
        artists: artists,
        deezer: deezer,
        discographies: discos,
        news: news,
        backup: backup,
        notifications: notifications,
      );
}
