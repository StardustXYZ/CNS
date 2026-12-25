import 'dart:async';

import 'package:cns/data/notifications.dart';
import 'package:cns/widgets/navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'copia_test.dart' show settingsScroll;
import 'fakes.dart';

void main() {
  setUp(() => NotificationStore.retryPause = Duration.zero);

  Future<TestApp> openSettings(WidgetTester tester, {void Function(TestApp app)? before}) async {
    tester.view.physicalSize = const Size(375 * 3, 812 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = TestApp();
    before?.call(app);
    await tester.pumpWidget(app.widget);
    await tester.tap(find.text('Accedi con Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(CnsMenu), matching: find.text('Impostazioni')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Notifiche su questo telefono'), 200, scrollable: settingsScroll());
    await tester.pumpAndSettle();
    return app;
  }

  bool switchOn(WidgetTester tester) => tester.widget<Switch>(find.byType(Switch).first).value;

  testWidgets('accese: chiede il permesso e registra il telefono; spente: lo toglie', (tester) async {
    final app = await openSettings(tester, before: (app) => app.push.allowed = true);
    expect(switchOn(tester), isFalse);
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(app.push.asked, ['permesso']);
    expect(app.phones.phones['capo'], {'telefono-di-prova': 'token-1'});
    expect(switchOn(tester), isTrue);
    expect(find.textContaining('Tocca una notifica'), findsOneWidget);

    // The Friday summary: off until turned on; if it cannot be saved it goes back
    await tester.tap(find.text('Riepilogo del venerdì'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Canzoni sui dischi di altri'));
    await tester.tap(find.text('Canzoni sui dischi di altri'));
    await tester.pumpAndSettle();
    expect(app.phones.alertsOn['capo'], {Alert.weekly, Alert.others});
    app.phones.refuse = true;
    await tester.tap(find.text('Riepilogo del venerdì'));
    await tester.pumpAndSettle();
    expect(app.notifications.alerts, {Alert.weekly, Alert.others});
    expect(find.textContaining('Non riesco a salvare la scelta'), findsOneWidget);
    app.phones.refuse = false;

    // A new token from Firebase: saved again
    app.push.refresh.add('token-2');
    await tester.pumpAndSettle();
    expect(app.phones.phones['capo'], {'telefono-di-prova': 'token-2'});

    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(app.phones.phones['capo'], isEmpty);
    expect(switchOn(tester), isFalse);
  });

  testWidgets('senza il permesso di Android resta spento, con la spiegazione', (tester) async {
    final app = await openSettings(tester);
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(switchOn(tester), isFalse);
    expect(app.phones.phones['capo'], isNull);
    expect(find.textContaining('Android non ha dato il permesso'), findsOneWidget);
  });

  testWidgets('già registrato: all’apertura risulta acceso e il token viene aggiornato', (tester) async {
    final app = await openSettings(tester, before: (app) {
      app.push
        ..granted = true
        ..currentToken = 'token-nuovo';
      app.phones.phones['capo'] = {'telefono-di-prova': 'token-vecchio'};
    });
    expect(switchOn(tester), isTrue);
    expect(app.phones.phones['capo'], {'telefono-di-prova': 'token-nuovo'});
  });

  testWidgets('permesso tolto nelle impostazioni del telefono: il telefono viene tolto e lo dice', (tester) async {
    final app = await openSettings(tester, before: (app) {
      app.phones.phones['capo'] = {'telefono-di-prova': 'token-1'};
    });
    expect(switchOn(tester), isFalse);
    expect(app.phones.phones['capo'], isEmpty);
    expect(find.textContaining('non permette più le notifiche'), findsOneWidget);
  });

  testWidgets("uscendo dall'account il telefono smette di ricevere le notifiche", (tester) async {
    final app = await openSettings(tester, before: (app) => app.push.allowed = true);
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(app.phones.phones['capo'], isNotEmpty);
    await tester.scrollUntilVisible(find.text('Esci'), -200, scrollable: settingsScroll());
    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Esci'));
    await tester.pumpAndSettle();
    expect(app.phones.phones['capo'], isEmpty);
    expect(find.text('Accedi con Google'), findsOneWidget);
  });

  testWidgets('il codice del telefono non arriva al primo colpo: riprova da sola e si accende', (tester) async {
    final app = await openSettings(tester, before: (app) => app.push
      ..allowed = true
      ..tokenFailures = 1);
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(switchOn(tester), isTrue);
    expect(app.phones.phones['capo'], {'telefono-di-prova': 'token-1'});
  });

  testWidgets("se non va, l'errore vero si legge sotto l'interruttore", (tester) async {
    final app = await openSettings(tester, before: (app) {
      app.push
        ..allowed = true
        ..tokenFailures = 2;
    });
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(switchOn(tester), isFalse);
    expect(find.textContaining('SERVICE_NOT_AVAILABLE'), findsOneWidget);

    app.phones.refuse = true;
    await tester.tap(find.text('Notifiche su questo telefono'));
    await tester.pumpAndSettle();
    expect(find.text('Firebase non ha salvato questo telefono (permission-denied).'), findsOneWidget);
  });

  testWidgets('logout durante la lettura non registra di nuovo il telefono', (tester) async {
    final app = TestApp();
    app.phones.pending = Completer<bool>();
    app.push.granted = true;
    app.phones.phones['capo'] = {'telefono-di-prova': 'token-1'};
    await app.account.signInWithGoogle();
    await tester.pump();
    expect(app.notifications.loading, isTrue);
    await app.account.signOut();
    app.phones.pending!.complete(true);
    await tester.pumpAndSettle();
    expect(app.phones.phones['capo'], isEmpty);
    expect(app.notifications.on, isFalse);
    expect(app.push.revoked, isTrue);
  });

  testWidgets('una scrittura terminata dopo il logout non lascia il telefono registrato', (tester) async {
    final app = TestApp();
    app.push.allowed = true;
    await app.account.signInWithGoogle();
    await tester.pump();
    app.phones.saving = Completer<void>();
    final enabling = app.notifications.setOn(true);
    await tester.pump();
    expect(app.notifications.busy, isTrue);
    await app.account.signOut();
    app.phones.saving!.complete();
    await enabling;
    expect(app.phones.phones['capo'], isEmpty);
    expect(app.notifications.on, isFalse);
  });

  testWidgets('il logout termina anche se la cancellazione Firestore non risponde', (tester) async {
    final app = TestApp();
    await app.account.signInWithGoogle();
    await tester.pump();
    app.phones.removing = Completer<void>();
    final logout = app.account.signOut();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(app.push.revoked, isTrue);
    expect(app.account.user, isNull);
    app.phones.removing!.complete();
    await logout;
  });

  testWidgets('logout senza rete revoca il token anche se Firestore rifiuta la rimozione', (tester) async {
    final app = await openSettings(tester, before: (app) => app.push.allowed = true);
    await app.notifications.setOn(true);
    app.phones.refuse = true;
    await app.account.signOut();
    await tester.pumpAndSettle();
    expect(app.push.currentToken, isNull);
    expect(app.account.user, isNull);
  });

  test('describeError: il codice di Firebase, oppure le prime parole', () {
    expect(describeError(Exception('[cloud_firestore/unavailable] The service is unavailable')), 'unavailable');
    expect(describeError('x' * 200).length, 121);
  });
}
