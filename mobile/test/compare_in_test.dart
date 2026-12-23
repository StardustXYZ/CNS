import 'package:cns/data/artists.dart';
import 'package:cns/data/compare_in.dart';
import 'package:cns/data/copia.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Map<String, dynamic> _doc(String key, String state, String record, String date) => {
  'chiave': key, 'stato': state, 'titolo': key.toUpperCase(), 'artisti': ['Altro'], //
  'disco': 'Disco $record', 'disco_id': record, 'data': date, 'copertina': '', 'link': 'https://www.deezer.com/track/1',
};

final _document = {
  'canzoni': [
    _doc('vecchia', 'certa', '1', '2001-01-01'),
    _doc('nuova', 'certa', '2', '2020-01-01'),
    _doc('forse', 'confermare', '9', '2010-01-01'),
    _doc('chissa', 'confermare', '9', '2010-01-01'),
  ],
};

List<String> _keys(List<CompareSong> songs) => [for (final s in songs) s.key];

void main() {
  final songs = songsOf(_document);

  test('le certe si vedono, le altre si confermano disco per disco', () {
    final view = splitSongs(songs);
    expect(_keys(view.shown), ['nuova', 'vecchia']);
    expect(_keys(view.toConfirm.single.songs), ['chissa', 'forse']);
    expect(songs.first.byline, 'Altro · Disco 1 · 2001');
  });

  test('è suo, non è suo, ascoltata e il ritorno indietro', () {
    var c = choose({}, ['forse', 'chissa'], mineChoice, 1);
    c = choose(c, ['forse'], notMineChoice, 2);
    expect(_keys(splitSongs(songs, c).shown), ['nuova', 'chissa', 'vecchia']);
    expect(_keys(splitSongs(songs, c).hidden), ['forse']);
    expect(_keys(splitSongs(songs, forget(c, 'forse')).toConfirm.single.songs), ['forse']);
    final heard = toggleHeard(toggleHeard({}, songs[0], 5), songs[2], 5);
    expect(splitSongs(songs, heard).heard, 2);
    final back = toggleHeard(toggleHeard(heard, songs[0], 6), songs[2], 6);
    expect(back.keys, ['forse']);
    expect(back['forse']!.state, mineChoice);
  });

  test('un documento rovinato non rompe la pagina, la copia tiene le scelte', () {
    expect(songsOf(null), isEmpty);
    expect(songsOf({'canzoni': [null, 3, {'chiave': 'a'}, {'titolo': 'b'}]}), isEmpty);
    expect(choicesFromJson({'a': 3, 'b': {'s': 'z'}, 'c': {'s': 'n', 't': 1}}).keys, ['c']);
    final backup = backupText(buildBackup(
      artists: [{'id': '80', 'nome': 'X', 'lista': 'controllare', 'compare': {'forse': {'s': 'c', 't': 1}}}],
      now: DateTime(2026, 12, 23),
    ));
    expect(parseBackup(backup).artists.single.$2['compare'], {'forse': {'s': 'c', 't': 1}});
  });

  Future<TestApp> open(WidgetTester tester, {bool searched = true, bool down = false}) async {
    tester.view.physicalSize = const Size(375 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = TestApp();
    app.artistsBackend.put('capo', '80', {'nome': 'League of Legends', 'lista': Lists.controllare, 'nota': ''});
    if (searched) app.artistsBackend.compare['80'] = _document;
    app.artistsBackend.compareDown = down;
    app.deezer.discographies['80'] = [release('Warriors', '2014-09-19')];
    await tester.pumpWidget(app.widget);
    await tester.tap(find.text('Accedi con Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('League of Legends'));
    await tester.pumpAndSettle();
    return app;
  }

  testWidgets('conferma, ascolto, nascondi e rimetti si salvano nell’artista', (tester) async {
    final app = await open(tester);
    Map<Object?, Object?> saved() => {
      for (final e in app.artistsBackend.saved('capo', '80')!.compare.entries) e.key: e.value.state,
    };
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    expect(find.text('Canzoni di League of Legends sui dischi di altri: 0 di 2 ascoltate.'), findsOneWidget);
    await tap(find.text('Da confermare: 1 disco'));
    await tap(find.text('È suo'));
    expect(saved(), {'forse': 'c', 'chissa': 'c'});
    await tap(find.byTooltip('Ascoltata: FORSE'));
    expect(saved(), {'forse': 'a', 'chissa': 'c'});
    await tap(find.byTooltip('Opzioni di NUOVA'));
    await tap(find.text('Non è suo'));
    expect(saved(), {'forse': 'a', 'chissa': 'c', 'nuova': 'n'});
    await tap(find.text('Nascoste perché non sue: 1'));
    await tap(find.text('Rimetti'));
    expect(saved(), {'forse': 'a', 'chissa': 'c'});
  });

  testWidgets('artista non ancora cercato e rete assente', (tester) async {
    await open(tester, searched: false);
    expect(find.textContaining('Non ancora cercate'), findsOneWidget);
  });

  testWidgets('se non si carica si può riprovare', (tester) async {
    final app = await open(tester, down: true);
    expect(find.text('Le canzoni non si sono caricate.'), findsOneWidget);
    app.artistsBackend.compareDown = false;
    await tester.ensureVisible(find.text('Riprova'));
    await tester.tap(find.text('Riprova'));
    await tester.pumpAndSettle();
    expect(find.text('NUOVA'), findsOneWidget);
  });
}
