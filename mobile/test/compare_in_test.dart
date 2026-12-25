import 'package:cns/data/artists.dart';
import 'package:cns/data/compare_in.dart';
import 'package:cns/data/copia.dart';
import 'package:cns/data/deezer.dart' show trackIdFromLink;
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

  const halo = {
    'id': 77, 'title': 'Halo (Live)', 'link': 'https://www.deezer.com/track/77', 'release_date': '2015-03-02', //
    'artist': {'id': 5, 'name': 'Altro'},
    'contributors': [{'id': 5, 'name': 'Altro'}, {'id': 80, 'name': 'League of Legends'}],
    'album': {'id': 9, 'title': 'Concerto', 'cover_big': '', 'release_date': '2015-03-01'},
  };

  test('una canzone aggiunta a mano: gli stessi dati del sito, resta se si ascolta, non è doppia', () {
    final (key, song) = addedSong(halo);
    expect(key, 'halo');
    expect(song['artisti'], ['Altro', 'League of Legends']);
    expect((song['disco'], song['disco_id'], song['data']), ('Concerto', '9', '2015-03-02'));
    var c = choicesFromJson({key: {'s': 'c', 't': 1, 'canzone': song}});
    final added = withAdded(songs, c).last;
    expect((added.added, added.title), (true, 'Halo (Live)'));
    c = toggleHeard(toggleHeard(c, added, 2), added, 3);
    expect(c[key]!.toJson(), {'s': 'c', 't': 3, 'canzone': song});
    expect(withAdded(songs, forget(c, key)).length, songs.length);
    expect(withAdded(songsOf({'canzoni': [_doc('halo', 'certa', '9', '2015')]}), c).length, 1);
    expect(withAdded(songsOf({'canzoni': [{..._doc('altra', 'certa', '9', '2015'), 'link': song['link']}]}), c).length, 1);
    expect(withAdded([], choicesFromJson({'a': {'s': 'c', 'canzone': 3}, 'b': {'s': 'c', 'canzone': {'titolo': 4}}})), isEmpty);
  });

  test('una canzone scritta a mano: artisti, chiave e sito del link', () {
    (String, Map<String, dynamic>) song({String title = 'Medicine', String by = ''}) =>
        writtenSong(title: title, artist: 'Harry Styles', by: by);
    expect(song().$1, 'medicine');
    expect(song().$2['artisti'], ['Harry Styles']);
    expect(song(by: 'harry styles').$2['artisti'], ['Harry Styles']);
    expect(song(by: 'Tyler, The Creator').$2['artisti'], ['Tyler, The Creator', 'Harry Styles']);
    expect(song(title: '?!').$1, 'a mano 63-33');
    expect(song(title: '唱').$1, '唱');
    for (final (link, site) in [
      ('https://www.deezer.com/track/1', 'deezer'),
      ('https://open.spotify.com/track/a', 'spotify'),
      ('https://spotify.link/a', 'spotify'),
      ('https://youtu.be/a', 'altro'),
      ('https://finto-spotify.com/a', 'altro'),
      ('javascript:alert(1)', ''),
      ('', ''),
    ]) {
      expect(linkSite(link), site, reason: link);
    }
  });

  testWidgets('«Scritta a mano»: si salva senza Deezer, si ascolta e si toglie', (tester) async {
    final app = await open(tester);
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Future<void> write(String hint, String text) =>
        tester.enterText(find.widgetWithText(TextField, hint), text);
    Choices saved() => app.artistsBackend.saved('capo', '80')!.compare;
    const link = 'Link, ad esempio di Spotify (facoltativo)';
    await tap(find.text('Aggiungi una canzone'));
    await tap(find.text('Scritta a mano'));
    await tap(find.text('Aggiungi'));
    expect(find.text('Scrivi il titolo della canzone.'), findsOneWidget);
    await write('Titolo', 'Medicine');
    await write(link, 'intent:qualcosa');
    await tap(find.text('Aggiungi'));
    expect(find.text('Il link deve cominciare con https://.'), findsOneWidget);
    expect(saved(), isEmpty);
    await write('Di chi è il disco (facoltativo)', 'Altro');
    await write(link, 'https://youtu.be/a');
    await tap(find.text('Aggiungi'));
    expect(saved()['medicine']!.song!['artisti'], ['Altro', app.artistsBackend.saved('capo', '80')!.nome]);
    await tap(find.byTooltip('Ascoltata: Medicine'));
    expect(saved()['medicine']!.state, heardChoice);
    await write('Titolo', 'MEDICINE');
    await tap(find.text('Aggiungi'));
    expect(find.text('C’è già: Medicine.'), findsOneWidget);
    await tap(find.byTooltip('Opzioni di Medicine'));
    expect(find.text('Apri il link'), findsOneWidget);
    expect(find.text('Apri su Deezer'), findsNothing);
    await tap(find.text('Togli dall’elenco'));
    expect(saved(), isEmpty);
  });

  test('il codice della canzone si legge dal link', () {
    expect(trackIdFromLink('https://www.deezer.com/it/track/3135556?utm=x'), '3135556');
    expect(trackIdFromLink('deezer.com/track/12'), '12');
    for (final no in ['https://www.deezer.com/it/album/12', 'https://example.com/track/12', 'Halo', '']) {
      expect(trackIdFromLink(no), isNull, reason: no);
    }
  });

  testWidgets('«Aggiungi una canzone»: dal link breve, poi si ascolta e si toglie', (tester) async {
    final app = await open(tester, searched: false);
    app.deezer.songs['77'] = halo;
    app.deezer.shortLinks['https://link.deezer.com/s/1'] = 'https://www.deezer.com/it/track/77';
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Future<void> add(String link) async {
      await tester.enterText(find.widgetWithText(TextField, 'https://www.deezer.com/track/…'), link);
      await tap(find.text('Aggiungi'));
    }

    Choices saved() => app.artistsBackend.saved('capo', '80')!.compare;
    await tap(find.text('Aggiungi una canzone'));
    await add('https://www.deezer.com/it/album/9');
    expect(find.text('Questo non è il link di una canzone di Deezer.'), findsOneWidget);
    await add('https://www.deezer.com/track/404');
    expect(find.text('Non trovato su Deezer.'), findsOneWidget);
    expect(saved(), isEmpty);
    await add('https://link.deezer.com/s/1');
    expect(saved()['halo']!.song!['titolo'], 'Halo (Live)');
    expect(find.text('Halo (Live)'), findsOneWidget);
    await tap(find.byTooltip('Ascoltata: Halo (Live)'));
    expect((saved()['halo']!.state, saved()['halo']!.song != null), ('a', true));
    await add('https://www.deezer.com/track/77');
    expect(find.text('C’è già: Halo (Live).'), findsOneWidget);
    await tap(find.byTooltip('Opzioni di Halo (Live)'));
    expect(find.text('Non è suo'), findsNothing);
    await tap(find.text('Togli dall’elenco'));
    expect(saved(), isEmpty);
  });

  testWidgets('se Deezer non indica l’artista, prima di aggiungere chiede', (tester) async {
    final app = await open(tester);
    app.deezer.songs['77'] = {...halo, 'contributors': null};
    await tester.tap(find.text('Aggiungi una canzone'));
    await tester.pumpAndSettle();
    for (final (answer, count) in [('Annulla', 0), ('Aggiungi', 1)]) {
      await tester.enterText(find.widgetWithText(TextField, 'https://www.deezer.com/track/…'), 'deezer.com/track/77');
      await tester.tap(find.text('Aggiungi'));
      await tester.pumpAndSettle();
      expect(find.text('Aggiungerla lo stesso?'), findsOneWidget);
      await tester.tap(find.text(answer).last);
      await tester.pumpAndSettle();
      expect(app.artistsBackend.saved('capo', '80')!.compare.length, count);
    }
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
