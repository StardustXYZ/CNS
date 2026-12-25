import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'account.dart';
import 'ascolto.dart';
import 'compare_in.dart';
import 'deezer.dart';
import 'discografia.dart' show kinds;
import 'segnalibro.dart';

/// The three lists of the web app: Controllare, Recuperando and the Archivio.
abstract final class Lists {
  static const controllare = 'controllare';
  static const recuperando = 'recuperando';
  static const archivio = 'archivio';

  static const labels = {controllare: 'Controllare', recuperando: 'Recuperando', archivio: 'Archivio'};
}

/// An artist saved in the account (utenti/{uid}/artisti/{deezerId}), as the web app writes it.
@immutable
class SavedArtist {
  const SavedArtist({
    required this.id,
    required this.nome,
    required this.lista,
    this.foto = '',
    this.link = '',
    this.fan = 0,
    this.nota = '',
    this.data = const {},
  });

  factory SavedArtist.fromMap(String id, Map<String, dynamic> d) => SavedArtist(
        id: id,
        nome: d['nome'] is String ? d['nome'] as String : '',
        lista: d['lista'] is String ? d['lista'] as String : Lists.controllare,
        foto: d['foto'] is String ? d['foto'] as String : '',
        link: d['link'] is String ? d['link'] as String : '',
        fan: d['fan'] is num ? (d['fan'] as num).toInt() : 0,
        nota: d['nota'] is String ? d['nota'] as String : '',
        data: d,
      );

  final String id;
  final String nome;
  final String lista;
  final String foto;
  final String link;
  final int fan;
  final String nota;
  final Map<String, dynamic> data; // everything, also the bookmark and the alerts

  /// The bookmark of Recuperando (web/segnalibro.js writes the same map).
  Fatte get fatte => fatteFromJson(data['fatte']);

  /// The songs ticked one by one (free order).
  Canzoni get canzoni => canzoniFromJson(data['canzoni']);

  /// What was decided about the songs of "Compare in".
  Choices get compare => choicesFromJson(data['compare']);

  /// The releases to listen to later, and the votes with their notes.
  Notes get ascoltare => notesFromJson(data['ascoltare']);
  Notes get voti => notesFromJson(data['voti']);

  /// The kinds this artist's catch-up includes (compilations are out by default).
  List<String> get tipiRecupero => _kinds(data['tipi_recupero']) ?? defaultKinds;

  /// The kinds of release this person is told about for this artist (all, unless changed).
  List<String> get tipiAvviso => _kinds(data['tipi_avviso']) ?? kinds.keys.toList();

  /// "Quando finisco, sposta in automatico in Controllare".
  bool get autoSposta => data['auto_sposta'] == true;

  /// "Tieni qui" chosen at the end of the discography.
  bool get fineTenuta => data['fine_tenuta'] == true;

  static List<String>? _kinds(Object? value) {
    if (value is! List) return null;
    final list = [for (final k in value) if (k is String && kinds.containsKey(k)) k];
    return list.isEmpty ? null : list;
  }
}

/// Firestore behind an interface, so the tests can do without it.
abstract class ArtistsBackend {
  bool get synced;
  Stream<List<SavedArtist>> watch(String uid);

  /// Adds artists found on Deezer to a list, all together (the import adds many).
  Future<void> add(String uid, List<DeezerArtist> artists, String lista);
  Future<void> move(String uid, String id, String lista);

  /// Changes some fields (list, note, bookmark, alerts…); the others stay.
  Future<void> update(String uid, String id, Map<String, dynamic> fields,
      {Map<List<String>, Object?> changes = const {}});
  Future<void> remove(String uid, String id);

  /// The songs of an artist on other people's records (written by GitHub), null if not searched yet.
  Future<Map<String, dynamic>?> compareIn(String id);
}

enum LoadState { idle, loading, ok, error }

/// The account's artists, kept up to date by Firestore while the account is admitted.
class ArtistStore extends ChangeNotifier {
  ArtistStore(this._account, this._backend) {
    _account.addListener(_follow);
    _follow();
  }

  final AccountStore _account;
  final ArtistsBackend? _backend;
  StreamSubscription<List<SavedArtist>>? _sub;
  String? _uid;

  bool get readyForBackup => state == LoadState.ok && _backend?.synced == true;

  LoadState state = LoadState.idle;
  List<SavedArtist> all = const [];

  void retry() {
    if (state == LoadState.error) _follow(retry: true);
  }

  /// Follows the account: starts watching when it is admitted, stops when it signs out.
  void _follow({bool retry = false}) {
    final user = _account.user;
    final uid = user != null && _account.admission == Admission.admitted ? user.uid : null;
    if (uid == _uid && !retry) return;
    _sub?.cancel();
    _uid = uid;
    if (!retry) all = const [];
    if (uid == null || _backend == null) {
      state = LoadState.idle;
    } else {
      state = LoadState.loading;
      _sub = _backend.watch(uid).listen((list) {
        all = list;
        state = LoadState.ok;
        notifyListeners();
      }, onError: (Object _) {
        state = LoadState.error;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  /// The artists of a list, by name (as the web app: accents and capitals do not count).
  List<SavedArtist> inList(String lista) =>
      all.where((a) => a.lista == lista).toList()..sort((a, b) => normalize(a.nome).compareTo(normalize(b.nome)));

  int count(String lista) => all.where((a) => a.lista == lista).length;

  SavedArtist? byId(String id) {
    for (final a in all) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _run(Future<void> Function(ArtistsBackend backend, String uid) action) async {
    final backend = _backend, uid = _uid;
    if (backend == null || uid == null) throw const AccountError('Fai prima l’accesso.');
    try {
      await action(backend, uid);
    } on AccountError {
      rethrow;
    } catch (err) {
      throw AccountError('Modifica non salvata: $err');
    }
  }

  /// Adds an artist found on Deezer, or moves it to [lista] if it is already saved (keeping its note).
  Future<void> add(DeezerArtist artist, String lista) => _run((b, uid) async {
        if (byId(artist.id) != null) {
          await b.move(uid, artist.id, lista);
        } else {
          await b.add(uid, [artist], lista);
        }
      });

  /// Adds many artists at once; the ones already saved are left where they are.
  /// Returns how many were added.
  Future<int> addMany(List<DeezerArtist> artists, String lista) async {
    final seen = <String>{};
    final fresh = [for (final a in artists) if (byId(a.id) == null && seen.add(a.id)) a];
    if (fresh.isEmpty) return 0;
    await _run((b, uid) => b.add(uid, fresh, lista));
    return fresh.length;
  }

  final _compareIn = <String, (DateTime, Map<String, dynamic>?)>{};

  /// GitHub's document of "Compare in", asked again after half an hour (it changes once a night).
  Future<Map<String, dynamic>?> compareIn(String id) async {
    final backend = _backend;
    if (backend == null) throw const AccountError('Fai prima l’accesso.');
    final saved = _compareIn[id];
    if (saved != null && DateTime.now().difference(saved.$1).inMinutes < 30) return saved.$2;
    final document = await backend.compareIn(id);
    _compareIn[id] = (DateTime.now(), document);
    return document;
  }

  Future<void> move(String id, String lista) => _run((b, uid) => b.move(uid, id, lista));
  Future<void> update(String id, Map<String, dynamic> fields) => _run((b, uid) => b.update(uid, id, fields));
  Future<void> updateProgress(SavedArtist before, Map<String, dynamic> fields) async {
    final changes = <List<String>, Object?>{};
    final other = {...fields};
    final marks = other.remove('fatte') as Fatte?;
    if (marks != null) {
      final old = before.fatte;
      final raw = before.data['fatte'];
      if (raw is Map) {
        for (final key in raw.keys.whereType<String>()) {
          final k = bookmarkKey(key);
          if (key != k && (old[k]?.state != marks[k]?.state || old[k]?.time != marks[k]?.time)) {
            changes[['fatte', key]] = null;
          }
        }
      }
      for (final k in {...old.keys, ...marks.keys}) {
        if (old[k]?.state != marks[k]?.state || old[k]?.time != marks[k]?.time) {
          if (marks[k] != null || raw is! Map || raw.containsKey(k)) changes[['fatte', k]] = marks[k]?.toJson();
        }
      }
    }
    final songs = other.remove('canzoni') as Canzoni?;
    if (songs != null) {
      final old = before.canzoni;
      final raw = before.data['canzoni'];
      if (raw is Map) {
        for (final key in raw.keys.whereType<String>()) {
          final k = bookmarkKey(key);
          final ticks = raw[key];
          if (ticks is! Map) continue;
          for (final tick in ticks.keys.whereType<String>()) {
            final song = savedTrackKey(tick);
            if ((k != key || tick != song) && old[k]?[song] != songs[k]?[song]) {
              changes[['canzoni', key, tick]] = null;
            }
          }
        }
      }
      for (final k in {...old.keys, ...songs.keys}) {
        for (final song in {...?old[k]?.keys, ...?songs[k]?.keys}) {
          if (old[k]?[song] == songs[k]?[song]) continue;
          final ticks = raw is Map ? raw[k] : null;
          if (songs[k]?[song] != null || (ticks is Map && ticks.containsKey(song))) {
            changes[['canzoni', k, song]] = songs[k]?[song];
          }
        }
      }
    }
    final compare = other.remove('compare') as Choices?;
    if (compare != null) {
      final old = before.compare;
      for (final k in {...old.keys, ...compare.keys}) {
        if (old[k]?.state != compare[k]?.state || old[k]?.time != compare[k]?.time) {
          changes[['compare', k]] = compare[k]?.toJson();
        }
      }
    }
    for (final (name, old) in [('ascoltare', before.ascoltare), ('voti', before.voti)]) {
      final next = other.remove(name) as Notes?;
      if (next == null) continue;
      for (final k in {...old.keys, ...next.keys}) {
        if (jsonEncode(old[k]) != jsonEncode(next[k])) changes[[name, k]] = next[k];
      }
    }
    if (changes.isNotEmpty || other.isNotEmpty) {
      await _run((b, uid) => b.update(uid, before.id, other, changes: changes));
    }
  }

  Future<void> remove(String id) => _run((b, uid) => b.remove(uid, id));

  @override
  void dispose() {
    _account.removeListener(_follow);
    _sub?.cancel();
    super.dispose();
  }
}
