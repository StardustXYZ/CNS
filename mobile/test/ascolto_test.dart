import 'package:cns/data/artists.dart';
import 'package:cns/data/ascolto.dart';
import 'package:cns/data/copia.dart';
import 'package:cns/widgets/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

SavedArtist _artist(Map<String, dynamic> d) => SavedArtist.fromMap('80', {'nome': 'Band', 'lista': 'controllare', ...d});

/// «Da ascoltare», voto e nota.
void main() {
  test('Da ascoltare: le ultime prima, senza quelle già ascoltate o non sue, dati rovinati ignorati', () {
    Map<String, dynamic> note(String title, int t) => {'titolo': title, 't': t, 'tipo': 'album'};
    final a = _artist({
      'ascoltare': {
        'album|uno': note('Uno', 1),
        'album|due': note('Due', 3),
        'album|tre': note('Tre', 2),
        'album|quattro': note('Quattro', 4),
        'album|vuota': {'titolo': 5},
        'album|rotta': 'x',
      },
      'fatte': {
        'album|due': {'s': 'a', 't': 1},
        'album|quattro': {'s': 'n', 't': 1},
      },
    });
    expect([for (final r in laterOf([a])) r.title], ['Tre', 'Uno']);
  });

  test('voto e nota: si salvano, si cambiano e si tolgono', () {
    var votes = withVote({}, 'k', 4, ' bello ', 1);
    expect(voteOf(_artist({'voti': votes}), 'k'), (4, 'bello'));
    votes = withVote(votes, 'k', 0, 'solo nota', 2);
    expect(voteOf(_artist({'voti': votes}), 'k'), (0, 'solo nota'));
    expect(withVote(votes, 'k', 0, '  ', 3), isEmpty);
    for (final bad in [9, -1, '4', null]) {
      expect(voteOf(_artist({'voti': {'k': {'v': bad}}}), 'k').$1, 0);
    }
  });

  test('la copia di sicurezza tiene Da ascoltare e i voti', () {
    final notes = {'k': {'v': 3, 'nota': '', 't': 1}};
    final text = backupText(buildBackup(
      artists: [{'id': '80', 'nome': 'X', 'lista': 'controllare', 'voti': notes, 'ascoltare': notes}],
      now: DateTime(2026, 12, 25),
    ));
    final saved = parseBackup(text).artists.single.$2;
    expect(saved['voti'], notes);
    expect(saved['ascoltare'], notes);
  });

  testWidgets('dal menu si mette da parte, si vota, e dalla lista si segna ascoltata', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = TestApp();
    app.artistsBackend.put('capo', '80', {'nome': 'Band', 'lista': 'recuperando', 'nota': ''});
    app.deezer.discographies['80'] = [release('Uno', '2001-01-01', 'album'), release('Due', '2002-01-01', 'album')];
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    SavedArtist saved() => app.artistsBackend.saved('capo', '80')!;
    await tester.pumpWidget(app.widget);
    await tap(find.text('Accedi con Google'));
    await tap(find.descendant(of: find.byType(CnsMenu), matching: find.text('Recuperando')));
    expect(find.text('Da ascoltare'), findsNothing);
    await tap(find.text('Band'));
    await tap(find.byTooltip('Opzioni di Due'));
    await tap(find.text('Ascolta più tardi'));
    expect(saved().ascoltare.values.single['titolo'], 'Due');
    await tap(find.byTooltip('Opzioni di Uno'));
    await tap(find.text('Ascolta più tardi'));
    await tap(find.byTooltip('Opzioni di Due'));
    expect(find.text('Togli da «Da ascoltare»'), findsOneWidget);
    await tap(find.text('Voto e nota'));
    await tap(find.text('4').last);
    await tester.enterText(find.widgetWithText(TextField, 'Cosa ne pensi (facoltativo)'), 'bello');
    await tap(find.text('Salva'));
    expect(voteOf(saved(), saved().voti.keys.single), (4, 'bello'));
    expect(find.textContaining('Voto 4'), findsOneWidget);
    await tap(find.byTooltip('Indietro'));
    await tap(find.text('Da ascoltare'));
    await tester.tap(find.byTooltip('Ascoltata: Due'));
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byTooltip('Ascoltata: Uno').evaluate().isNotEmpty) await tester.tap(find.byTooltip('Ascoltata: Uno'));
    await tester.pumpAndSettle();
    expect(saved().ascoltare.values.single['titolo'], 'Uno', reason: 'a double tap leaves the row below alone');
    await tester.pump(const Duration(milliseconds: 600));
    await tap(find.byTooltip('Togli Uno'));
    expect(saved().ascoltare, isEmpty);
    expect(saved().fatte.values.single.state, 'a');
    expect(find.text('Niente da ascoltare'), findsOneWidget);
  });
}
