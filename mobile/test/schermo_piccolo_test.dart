import 'package:cns/data/artists.dart';
import 'package:cns/data/discografia.dart';
import 'package:cns/data/news.dart';
import 'package:cns/pages/artist_page.dart';
import 'package:cns/widgets/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _long = 'Quella volta che siamo partiti senza sapere dove andare Supercalifragilistichespiralidoso';
const _name = 'Orchestra Filarmonica Internazionale di Precipitevolissimevolmente';

/// The narrowest phone with large text and long names: nothing overflows and everything opens.
void main() {
  Future<TestApp> open(WidgetTester tester, void Function(TestApp app) before, {Size size = const Size(320, 640)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = TestApp();
    before(app);
    await tester.pumpWidget(app.widget);
    await tester.ensureVisible(find.text('Accedi con Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accedi con Google'));
    await tester.pumpAndSettle();
    return app;
  }

  Finder menu(String label) => find.bySemanticsLabel(RegExp('^$label'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    for (final step in [200.0, -200.0]) {
      final pages = find.byType(CustomScrollView).hitTestable();
      for (var i = 0; i < 30 && finder.evaluate().isEmpty && pages.evaluate().isNotEmpty; i++) {
        await tester.drag(pages.last, Offset(0, -step), warnIfMissed: false);
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  /// The whole page, a screen at a time: an overflow anywhere is an error.
  Future<void> scrollAll(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -350), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> song(String key, String state, String record) => {
    'chiave': key, 'stato': state, 'titolo': '$_long $key', 'artisti': [_name], 'disco': '$_long $record',
    'disco_id': record, 'data': '2019-01-01', 'copertina': '', 'link': 'https://www.deezer.com/track/1',
  };

  void artist(TestApp app, String lista, {Map<String, dynamic> more = const {}}) {
    app.artistsBackend
      ..put('capo', '1', {'nome': _name, 'lista': lista, 'fan': 123456789, 'nota': _long, ...more})
      ..compare['1'] = {
        'canzoni': [for (var i = 0; i < 10; i++) song('s$i', 'certa', 'a$i'), song('x', 'confermare', 'z')],
      };
    app.deezer.discographies['1'] = [
      release(_long, '2020-05-01', 'album'),
      release('$_long (Deluxe Edition)', '2020-06-01', 'album'),
      release('Altro', '', 'compile'),
      release('$_long due', '2021-05-01', 'ep'),
    ];
    app.deezer.similar['1'] = [deezerArtist('2', _name), deezerArtist('3', 'Alfa')];
  }

  for (final (name, size) in [('320 px', const Size(320, 640)), ('di traverso', const Size(740, 360)), ('tablet', const Size(1000, 1300))]) {
    for (final lista in Lists.labels.keys) {
      testWidgets('$name: pagina dell’artista in $lista, con «Compare in»', (tester) async {
        await open(tester, (app) => artist(app, lista), size: size);
        if (lista == Lists.recuperando) await tap(tester, menu('Recuperando'));
        if (lista == Lists.archivio) await tap(tester, find.textContaining('Archivio ('));
        await tap(tester, find.text(_name));
        expect(find.byType(ArtistPage), findsOneWidget);
        await scrollAll(tester);
        for (final label in ['Da confermare: 1 disco', 'Mostra le altre 2']) {
          await tap(tester, find.text(label));
        }
        await scrollAll(tester);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('$name: canzoni, menu di una canzone e fine della discografia', (tester) async {
      final app = await open(tester, (app) {
        artist(app, Lists.recuperando, more: {'tipi_recupero': ['ep']});
        final ep = app.deezer.discographies['1']!.last;
        app.deezer.trackLists[ep.id] = [
          for (var i = 1; i <= 3; i++) Track(id: '$i', title: '$_long $i', duration: 4000, disk: i < 3 ? 1 : 2, position: i),
        ];
      }, size: size);
      await tap(tester, menu('Recuperando'));
      await tap(tester, find.text(_name));
      await tap(tester, find.text('Prossima da ascoltare'));
      await scrollAll(tester);
      await tap(tester, find.byTooltip('Indietro'));
      await tap(tester, find.widgetWithText(CnsButton, 'Ascoltato'));
      expect(find.text('Sposta in Controllare'), findsOneWidget);
      await tap(tester, find.text('Tieni qui'));
      expect(app.artists.byId('1')!.fineTenuta, isTrue);
      await tap(tester, find.byTooltip('Opzioni di $_long s0'));
      expect(find.text('Apri su Spotify'), findsOneWidget);
      await tap(tester, find.text('Non è suo'));
      expect(app.artists.byId('1')!.compare['s0']!.state, 'n');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: Novità, In arrivo e Impostazioni', (tester) async {
      await open(tester, (app) {
        NewsItem item(String id, String date) => NewsItem(
          id: id, titolo: _long, artista: _name, artistaId: '1', tipo: 'featuring', data: date,
          link: 'https://www.deezer.com/album/1', notificata: DateTime(2025, 11, 14, 9),
        );
        app.newsBackend.novita['capo'] = [item('1', '2025-11-14'), item('2', '')];
        app.newsBackend.anteprime['capo'] = [item('3', '2026-11-15'), item('4', '2026-12-25')];
      }, size: size);
      await tap(tester, menu('Novità'));
      await scrollAll(tester);
      await tap(tester, menu('Impostazioni'));
      await scrollAll(tester);
      await tap(tester, find.text('Elimina l’account'));
      expect(find.text('Eliminare l’account?'), findsOneWidget);
      await tap(tester, find.text('Annulla'));
      expect(tester.takeException(), isNull);
    });
  }
}
