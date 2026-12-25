import 'package:cns/data/news.dart';
import 'package:cns/data/release_labels.dart';
import 'package:cns/widgets/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

NewsItem _item(String titolo, String data) => NewsItem(
  id: titolo,
  titolo: titolo,
  artista: 'Ava & Max',
  artistaId: '1',
  tipo: 'album',
  data: data,
  notificata: DateTime(2026, 11, 14),
);

/// Il calendario delle uscite e «Aggiungi al calendario».
void main() {
  test('Aggiungi al calendario: giorno intero, anche a fine anno, e niente con una data rovinata', () {
    final url = Uri.parse(calendarUrl(_item('Uno #1', '2026-12-31'))!);
    expect(url.host, 'calendar.google.com');
    expect(url.queryParameters['dates'], '20261231/20270101');
    expect(url.queryParameters['text'], 'Esce Uno #1 (Ava & Max)');
    for (final day in ['', '2026-02-30', 'boh']) {
      expect(calendarUrl(_item('X', day)), isNull);
    }
  });

  test('i mesi: in arrivo dal primo, già uscite dall’ultimo', () {
    final (coming, out) = calendarOf(
      [_item('B', '2026-12-25'), _item('C', '2027-01-08')],
      [_item('D', '2026-11-02'), _item('E', '2026-12-24'), _item('F', '2026-11-20'), _item('?', '')],
      DateTime(2026, 12, 25),
    );
    Map<String, List<String>> names(Months m) => {for (final e in m.entries) e.key: [for (final n in e.value) n.titolo]};
    expect(names(coming), {'dicembre 2026': ['B'], 'gennaio 2027': ['C']});
    expect(names(out).entries.map((e) => (e.key, e.value.join())), [('dicembre 2026', 'E'), ('novembre 2026', 'FD')]);
  });

  testWidgets('da Novità si apre il calendario, con i mesi', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = TestApp(); // today: 15/11/2026
    app.newsBackend.anteprime['capo'] = [_item('Presto', '2026-12-04')];
    app.newsBackend.novita['capo'] = [_item('Uscita', '2026-11-13')];
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(app.widget);
    await tap(find.text('Accedi con Google'));
    await tap(find.descendant(of: find.byType(CnsMenu), matching: find.text('Novità')));
    expect(find.text('Aggiungi al calendario'), findsOneWidget);
    await tap(find.text('Calendario delle uscite'));
    expect(find.text('dicembre 2026'), findsOneWidget);
    expect(find.text('novembre 2026'), findsOneWidget);
    expect(find.text('Aggiungi al calendario'), findsOneWidget); // only what is still to come
    expect(tester.takeException(), isNull);
  });
}
