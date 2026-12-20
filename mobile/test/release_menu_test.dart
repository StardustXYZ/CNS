import 'package:cns/data/artists.dart';
import 'package:cns/data/discografia.dart';
import 'package:cns/data/home_widget_sync.dart';
import 'package:cns/data/segnalibro.dart';
import 'package:cns/pages/random_pick.dart';
import 'package:cns/widgets/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

/// Il menu "⋯" di un'uscita (T23) e «Non è suo» (T24, T25).
void main() {
  final opened = <String>[];

  Future<TestApp> open(
    WidgetTester tester, {
    String lista = Lists.recuperando,
    Map<String, dynamic> extra = const {},
  }) async {
    tester.view.physicalSize = const Size(390, 2400); // tutta la pagina senza scorrere
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    opened.clear();
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final app = TestApp();
    app.artistsBackend.put('capo', '80', {'nome': 'Band', 'lista': lista, 'nota': '', ...extra});
    app.deezer.discographies['80'] = [
      release('Uno', '2001-01-01', 'album'),
      release('Due', '2002-01-01', 'album'),
      release('Tre', '2003-01-01', 'album'),
      release('Raccolta', '2004-01-01', 'compile'),
    ];
    await tester.pumpWidget(app.widget);
    await tester.tap(find.text('Accedi con Google'));
    await tester.pumpAndSettle();
    if (lista == Lists.recuperando) {
      await tester.tap(find.descendant(of: find.byType(CnsMenu), matching: find.text('Recuperando')));
      await tester.pumpAndSettle();
    } else if (lista == Lists.archivio) {
      await tester.tap(find.textContaining('Archivio ('));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Band'));
    await tester.pumpAndSettle();
    return app;
  }

  Finder sheet(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  Future<void> choose(WidgetTester tester, String title, [String? option]) async {
    await tester.tap(find.byTooltip('Opzioni di $title'));
    await tester.pumpAndSettle();
    if (option == null) return;
    await tester.tap(sheet(option));
    await tester.pumpAndSettle();
  }

  Map<String, String> marks(TestApp app) => {
    for (final e in app.artistsBackend.saved('capo', '80')!.fatte.entries) e.key: e.value.state,
  };
  Map<String, dynamic> done(Map<String, String> states) => {
    'fatte': {
      for (final (i, e) in states.entries.indexed) e.key: {'s': e.value, 't': i + 1},
    },
  };

  testWidgets('le voci cambiano con la lista, il tipo e il segno', (tester) async {
    const all = [
      'Ascoltato',
      'Arrivato qui',
      'Annulla ascolto',
      'Annulla salto',
      'Apri su Spotify',
      'Apri su Deezer',
      'Non è suo',
    ];
    Future<void> expectOptions(String title, List<String> options) async {
      await choose(tester, title);
      for (final o in all) {
        expect(sheet(o), options.contains(o) ? findsOneWidget : findsNothing, reason: '$title: $o');
      }
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }

    const links = ['Apri su Spotify', 'Apri su Deezer', 'Non è suo'];
    await open(tester, extra: done({'album|uno': 'a', 'album|due': 's'}));
    await expectOptions('Uno', ['Annulla ascolto', ...links]);
    await expectOptions('Due', ['Annulla salto', ...links]);
    await expectOptions('Tre', ['Ascoltato', 'Arrivato qui', ...links]);
    await expectOptions('Raccolta', links); // tipo escluso dal recupero
    for (final lista in [Lists.controllare, Lists.archivio]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, lista: lista);
      await expectOptions('Uno', links);
    }
  });

  testWidgets('Ascoltato segna solo quella, Arrivato qui le altre fino a lì senza toccare le saltate', (tester) async {
    final app = await open(tester, extra: done({'album|uno': 's'}));
    await choose(tester, 'Tre', 'Ascoltato');
    expect(marks(app), {'album|uno': 's', 'album|tre': 'a'});
    await choose(tester, 'Tre', 'Annulla ascolto');
    expect(marks(app), {'album|uno': 's'});
    await choose(tester, 'Due', 'Arrivato qui');
    expect(marks(app), {'album|uno': 's', 'album|due': 'a'});
    await choose(tester, 'Uno', 'Annulla salto');
    expect(marks(app), {'album|due': 'a'});
  });

  testWidgets('Spotify e Deezer aprono il loro link e non scrivono niente', (tester) async {
    final app = await open(tester);
    await choose(tester, 'Due', 'Apri su Spotify');
    await choose(tester, 'Due', 'Apri su Deezer');
    final deezer = app.deezer.discographies['80']![1].link;
    expect(opened, [spotifySearchUrl('Band', 'Due'), deezer]);
    expect(app.artistsBackend.writes, 0);
  });

  testWidgets('Non è suo: Annulla non scrive, Nascondi la toglie ovunque, Rimetti la riporta', (tester) async {
    final app = await open(tester, extra: done({'album|uno': 'a'}));
    await choose(tester, 'Due', 'Non è suo');
    expect(find.text('Nascondere «Due»?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(app.artistsBackend.writes, 0);

    await choose(tester, 'Due', 'Non è suo');
    // un altro telefono segna «Tre» mentre la finestra è aperta: deve restare
    final db = app.artistsBackend;
    db.put('capo', '80', {
      ...db.docs['capo']!['80']!,
      'fatte': {
        'album|uno': {'s': 'a', 't': 1},
        'album|tre': {'s': 's', 't': 5},
      },
    });
    await tester.tap(find.text('Nascondi'));
    await tester.pumpAndSettle();
    expect(marks(app), {'album|uno': 'a', 'album|tre': 's', 'album|due': 'n'});
    await tester.tap(find.text('Tieni qui')); // era l'ultima che mancava
    await tester.pumpAndSettle();
    expect(find.byTooltip('Opzioni di Due'), findsNothing);
    expect(find.text('Tutte 3'), findsOneWidget);
    final artist = db.saved('capo', '80')!;
    final queue = queueOf(groupReleases(app.discos.entry('80').releases, 'Band'), artist.fatte, artist.tipiRecupero);
    expect((queue.total, queue.done), (2, 2));
    expect(candidates([artist], app.discos), isEmpty);
    expect(nextText(artist, app.discos.entry('80')).titolo, isNot('Due'));

    await tester.tap(find.text('Annulla l’ultimo')); // toglie «Tre», non la nascosta
    await tester.pumpAndSettle();
    expect(marks(app), {'album|uno': 'a', 'album|due': 'n'});
    await tester.tap(find.text('Nascoste perché non sue: 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rimetti'));
    await tester.pumpAndSettle();
    expect(marks(app), {'album|uno': 'a'});
    expect(find.byTooltip('Opzioni di Due'), findsOneWidget);
    expect(find.textContaining('Nascoste perché'), findsNothing);
    expect(nextText(db.saved('capo', '80')!, app.discos.entry('80')).titolo, 'Due');
  });

  testWidgets('nascondere l’ultima che manca finisce la discografia, con e senza spostamento', (tester) async {
    final almost = done({'album|uno': 'a', 'album|due': 'a'});
    var app = await open(tester, extra: almost);
    await choose(tester, 'Tre', 'Non è suo');
    await tester.tap(find.text('Nascondi'));
    await tester.pumpAndSettle();
    expect(find.text('Hai ascoltato tutte e 2 le uscite scelte. Cosa ne facciamo?'), findsOneWidget);
    expect(app.artistsBackend.saved('capo', '80')!.lista, Lists.recuperando);

    await tester.pumpWidget(const SizedBox());
    app = await open(tester, extra: {...almost, 'auto_sposta': true});
    await choose(tester, 'Tre', 'Non è suo');
    await tester.tap(find.text('Nascondi'));
    await tester.pumpAndSettle();
    expect(app.artistsBackend.saved('capo', '80')!.lista, Lists.controllare);
  });
}
