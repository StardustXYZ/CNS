import 'dart:async';

import 'package:cns/data/copia.dart';
import 'package:cns/data/news.dart';
import 'package:cns/home.dart';
import 'package:cns/pages/artist_page.dart';
import 'package:cns/widgets/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// Situations that were not covered: no connection, slow answers, a clock that is late.
void main() {
  Future<TestApp> open(WidgetTester tester, {void Function(TestApp app)? before, bool settle = true}) async {
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = TestApp();
    before?.call(app);
    await tester.pumpWidget(app.widget);
    await tester.tap(find.text('Accedi con Google'));
    if (settle) await tester.pumpAndSettle();
    return app;
  }

  Finder menu(String label) => find.descendant(of: find.byType(CnsMenu), matching: find.text(label));

  NewsItem nuova(DateTime when) =>
      NewsItem(id: '1', titolo: 'Nuova', artista: 'Ava Max', artistaId: '4050205', tipo: 'single', notificata: when);

  testWidgets('una ricerca lenta non riporta risultati dopo aver cancellato o cambiato il testo', (tester) async {
    final first = Completer<void>(), second = Completer<void>();
    await open(tester, before: (app) {
      app.deezer.slow['Amy Lee'] = first;
      app.deezer.slow['Eminem'] = second;
    });
    await tester.tap(find.text('Aggiungi un artista'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Amy Lee');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), '');
    first.complete();
    await tester.pumpAndSettle();
    expect(find.text('Aggiungi'), findsNothing); // the box is empty: no results

    await tester.enterText(find.byType(TextField), 'Eminem');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), 'Daft Punk');
    second.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Cerco su Deezer…'), findsOneWidget); // not the results of the old name
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('4 mln di fan · 10 uscite'), findsOneWidget);
  });

  testWidgets('andare da Controllare a Impostazioni non segna come viste le Novità', (tester) async {
    final app = await open(
      tester,
      before: (app) {
        app.seen.value = DateTime(2026, 11, 15, 12).millisecondsSinceEpoch;
        app.newsBackend.novita['capo'] = [nuova(DateTime(2026, 11, 15, 15))];
      },
    );
    await tester.tap(menu('Impostazioni'));
    await tester.pumpAndSettle();
    expect(tester.widget<CnsMenu>(find.byType(CnsMenu)).selectedIndex, 3);
    expect(app.news.unseen, 1);
    await tester.tap(menu('Novità'));
    await tester.pumpAndSettle();
    expect(app.news.unseen, 0);
  });

  testWidgets('con l’orologio indietro aprire Novità toglie il numero e la pagina si ferma', (tester) async {
    final app = await open(
      tester,
      before: (app) => app.newsBackend.novita['capo'] = [nuova(DateTime(2026, 11, 15, 16, 5))], // five minutes ahead
    );
    expect(app.news.unseen, 1);
    await tester.tap(menu('Novità'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(app.news.unseen, 0);
  });

  testWidgets('il widget apre l’artista anche se le liste arrivano dopo', (tester) async {
    final lists = Completer<void>();
    await open(
      tester,
      settle: false,
      before: (app) {
        app.artistsBackend
          ..loading = lists
          ..put('capo', '15741', {'nome': 'Amy Lee', 'lista': 'recuperando'});
        widgetLink.value = Uri.parse('cns://artista/15741');
      },
    );
    addTearDown(() => widgetLink.value = null);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    lists.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ArtistPage), findsOneWidget);
    expect(widgetLink.value, isNull);
  });

  testWidgets('senza rete togliere un artista riporta alla lista', (tester) async {
    final app = await open(
      tester,
      before: (app) => app.artistsBackend
        ..ack = Completer<void>()
        ..put('capo', '15741', {'nome': 'Amy Lee', 'lista': 'controllare'}),
    );
    await tester.tap(find.text('Amy Lee'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Togli dalle liste'), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Togli dalle liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Togli'));
    await tester.pumpAndSettle();
    expect(app.artists.all, isEmpty);
    expect(find.byType(ArtistPage), findsNothing);
    expect(find.text('Amy Lee tolto dalle liste.'), findsOneWidget);
  });

  testWidgets('due tocchi veloci su «Ascoltato» segnano una sola uscita', (tester) async {
    final app = await open(
      tester,
      before: (app) {
        app.artistsBackend.put('capo', '15741', {'nome': 'Amy Lee', 'lista': 'recuperando'});
        app.deezer.discographies['15741'] = [
          for (final (i, title) in ['Uno', 'Due', 'Tre'].indexed) release(title, '202$i-01-01'),
        ];
      },
    );
    await tester.tap(menu('Recuperando'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amy Lee'));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.widgetWithText(CnsButton, label));
      await tester.pump(const Duration(milliseconds: 100));
    }

    int marked() => app.artistsBackend.saved('capo', '15741')!.fatte.length;
    await tap('Ascoltato');
    await tap('Ascoltato');
    await tap('Salta');
    expect(marked(), 1);
    await tester.pump(const Duration(milliseconds: 500));
    await tap('Ascoltato');
    expect(marked(), 2);
  });

  testWidgets('senza rete «Ripristina» dice che si salverà dopo', (tester) async {
    final ack = Completer<void>();
    final app = await open(
      tester,
      before: (app) {
        app.backupBackend.ack = ack;
        app.files.toPick =
            '{"formato":"cns-copia","versione":1,"artisti":[{"id":"1","nome":"Alfa","lista":"archivio"}],'
            '"impostazioni":{"ntfy":"cns-prova"}}';
      },
    );
    await tester.tap(menu('Impostazioni'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ripristina'), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Ripristina'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ripristina'));
    await tester.pump(const Duration(seconds: 1));
    const waiting = 'Sei senza connessione: si salva da solo quando torna la rete.';
    expect(find.text(waiting), findsNothing);
    // All of the copy is with Firestore, that keeps it: the topic does not wait for the artists
    expect(app.backupBackend.settings['capo'], {'ntfy': 'cns-prova'});
    await tester.pump(const Duration(seconds: 4));
    expect(find.text(waiting), findsOneWidget);
    ack.complete();
    await tester.pumpAndSettle();
    expect(find.text('Ripristinato 1 artista ✓'), findsOneWidget);
    expect(find.text(waiting), findsNothing);
  });

  test('un campo rovinato nella copia si lascia fuori, l’artista resta', () {
    final backup = parseBackup(
      '{"formato":"cns-copia","versione":1,"artisti":[{"id":"1","nome":"Alfa","lista":"archivio",'
      '"fan":"molti","foto":5,"link":"javascript:x","fatte":[1],"canzoni":"no","compare":3,'
      '"tipi_recupero":"album","tipi_avviso":["single"],"auto_sposta":"si","fine_tenuta":true}]}',
    );
    expect(backup.artists.single.$2, {
      'nome': 'Alfa',
      'lista': 'archivio',
      'nota': '',
      'tipi_avviso': ['single'],
      'fine_tenuta': true,
    });
  });

  testWidgets('la copia con un solo artista lo dice al singolare', (tester) async {
    await open(tester, before: (app) => app.artistsBackend.put('capo', '1', {'nome': 'Alfa', 'lista': 'archivio'}));
    await tester.tap(menu('Impostazioni'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Salva la copia'), 300, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Salva la copia'));
    await tester.pumpAndSettle();
    expect(find.text('Copia salvata: 1 artista ✓'), findsOneWidget);
  });
}
