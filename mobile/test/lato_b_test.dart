import 'dart:async';

import 'package:cns/data/artists.dart';
import 'package:cns/data/updates.dart';
import 'package:cns/pages/app_info.dart';
import 'package:cns/theme.dart';
import 'package:cns/widgets/controls.dart';
import 'package:cns/widgets/feedback.dart';
import 'package:cns/widgets/navigation.dart';
import 'package:cns/widgets/vinyl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  void phone(WidgetTester tester, {Size size = const Size(390, 844), double scale = 1}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder menu(String label) => find.descendant(of: find.byType(CnsMenu), matching: find.text(label));

  testWidgets('Le azioni di accesso e delle liste hanno un nome e una zona di almeno 48 px', (tester) async {
    phone(tester);
    final app = TestApp();
    await tester.pumpWidget(app.widget);
    Future<void> checkTargets() async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    await checkTargets();
    await tap(tester, find.text('Accedi con email e password'));
    await checkTargets();
    await tap(tester, find.byTooltip('Indietro'));
    await tap(tester, find.text('Accedi con Google'));
    await checkTargets();
  }, semanticsEnabled: true);

  testWidgets('Privacy prima di entrare, ritorno e campi di registrazione', (tester) async {
    phone(tester);
    final app = TestApp();
    await tester.pumpWidget(app.widget);
    expect(tester.getSize(find.byType(Vinyl)), const Size.square(132));
    await tap(tester, find.text('Privacy'));
    expect(find.byType(PrivacyPage), findsOneWidget);
    for (final (title, text) in PrivacyPage.sections) {
      expect(find.text(title), findsOneWidget);
      expect(find.text(text), findsOneWidget);
    }
    await tap(tester, find.byTooltip('Indietro'));
    expect(app.account.user, isNull);
    await tap(tester, find.text('Accedi con email e password'));
    await tap(tester, find.text('Sono nuovo'));
    expect(find.text('Almeno 6 caratteri'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'nuovo@example.org');
    await tester.enterText(find.byType(TextField).last, '123');
    await tap(tester, find.text('Crea l’account'));
    expect(find.text('La password deve avere almeno 6 caratteri.'), findsOneWidget);
    expect(app.accountBackend.sent, isEmpty);
    await tester.enterText(find.byType(TextField).last, '12345678');
    await tap(tester, find.byTooltip('Mostra la password'));
    expect(tester.widget<TextField>(find.byType(TextField).last).obscureText, isFalse);
    await tap(tester, find.byTooltip('Nascondi la password'));
    expect(tester.widget<TextField>(find.byType(TextField).last).obscureText, isTrue);
    await tap(tester, find.text('Crea l’account'));
    expect(find.text('Conferma la tua email'), findsOneWidget);
    expect(find.textContaining('nuovo@example.org', findRichText: true), findsOneWidget);
    await tap(tester, find.text('Rimanda l’email'));
    expect(app.accountBackend.sent, List.filled(2, 'conferma:nuovo@example.org'));
    await tap(tester, find.text('Ho confermato'));
    expect(find.byType(CnsMenu), findsNothing);
    app.accountBackend.verifiedEmails.add('nuovo@example.org');
    await tap(tester, find.text('Ho confermato'));
    expect(find.byType(CnsMenu), findsOneWidget);
  });

  testWidgets('Password dimenticata mostra l’errore sul campo e invia solo con email valida', (tester) async {
    phone(tester);
    final app = TestApp();
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con email e password'));
    await tap(tester, find.text('Password dimenticata?'));
    expect(
      find.text('Scrivi prima la tua email, poi tocca di nuovo «Password dimenticata?».', skipOffstage: false),
      findsOneWidget,
    );
    expect(tester.widget<CnsField>(find.byType(CnsField).first).invalid, isTrue);
    expect(app.accountBackend.sent, isEmpty);
    await tester.enterText(find.byType(TextField).first, ' amico@example.com ');
    await tap(tester, find.text('Password dimenticata?'));
    expect(app.accountBackend.sent, ['password:amico@example.com']);
    expect(tester.widget<CnsField>(find.byType(CnsField).first).invalid, isFalse);
    expect(find.textContaining('Scrivi prima'), findsNothing);
    expect(find.widgetWithText(SnackBar, 'Ti ho mandato un’email per scegliere una nuova password.'), findsOneWidget);
  });

  testWidgets('Accesso offline, Riprova riapre le liste senza un secondo accesso', (tester) async {
    phone(tester);
    final app = TestApp();
    app.accountBackend.offline = true;
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con Google'));
    expect(find.text('Non riesco a controllare l’accesso'), findsOneWidget);
    expect(find.text('Esci dall’account'), findsOneWidget);
    expect(find.byType(CnsMenu), findsNothing);
    app.accountBackend.offline = false;
    await tap(tester, find.text('Riprova'));
    expect(find.text('Nessun artista da controllare'), findsOneWidget);
    expect(app.account.user!.uid, 'capo');
    expect(app.artistsBackend.writes, 0);
  });

  testWidgets('Le liste restano in caricamento fino alla risposta e rispettano il movimento ridotto', (tester) async {
    phone(tester);
    final app = TestApp();
    final pending = app.artistsBackend.loading = Completer<void>();
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con Google'));
    expect(find.text('Carico le tue liste'), findsOneWidget);
    final vinyl = find.byWidgetPredicate((w) => w is Vinyl && w.spinning);
    expect(tester.widget<Vinyl>(vinyl).arm, isTrue);
    final rotation = tester.widget<RotationTransition>(
      find.descendant(of: vinyl, matching: find.byType(RotationTransition)),
    );
    await tester.pump(const Duration(milliseconds: 450));
    expect(rotation.turns.value, 0);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Nessun artista da controllare'), findsOneWidget);
    await tap(tester, menu('Recuperando'));
    expect(find.text('Nessuna discografia da recuperare'), findsOneWidget);
    expect(find.text('Aggiungi un artista'), findsOneWidget);
    await tap(tester, menu('Novità'));
    expect(find.text('Nessuna novità per ora'), findsOneWidget);
    expect(find.text('Riprova'), findsNothing);
  });

  testWidgets('Riprova rilegge le liste e le Novità e mostra i dati ricevuti', (tester) async {
    phone(tester);
    final app = TestApp();
    app.artistsBackend.offline = true;
    app.newsBackend.offline = true;
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con Google'));
    expect(find.text('Non riesco a leggere le tue liste'), findsOneWidget);
    expect(find.text('Nessun artista da controllare'), findsNothing);
    app.artistsBackend.offline = false;
    app.artistsBackend.put('capo', '1', {'nome': 'Artista salvato', 'lista': Lists.controllare});
    await tap(tester, find.text('Riprova'));
    expect(find.text('Artista salvato'), findsOneWidget);
    expect(app.artistsBackend.writes, 0);
    await tap(tester, menu('Novità'));
    expect(find.text('Non riesco a leggere le Novità'), findsOneWidget);
    app.newsBackend.offline = false;
    await tap(tester, find.text('Riprova'));
    expect(app.news.state, LoadState.ok);
    expect(find.text('Nessuna novità per ora'), findsOneWidget);
  });

  testWidgets('Notifica in alto solo se abilitata, apertura di Novità e chiusura a tempo', (tester) async {
    phone(tester);
    final app = TestApp();
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con Google'));
    app.push.messages.add('Disattivata');
    await tester.pumpAndSettle();
    expect(find.byType(ForegroundNotice), findsNothing);
    app.push.granted = true;
    await app.notifications.setOn(true);
    app.push.messages.add('Una novità\nUn album nuovo.');
    await tester.pumpAndSettle();
    expect(find.text('Un album nuovo. Tocca per aprire Novità.'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Una novità')).dy, lessThan(60));
    await tap(tester, find.text('Una novità'));
    expect(find.byType(ForegroundNotice), findsNothing);
    expect(tester.widget<CnsMenu>(find.byType(CnsMenu)).selectedIndex, novitaIndex);
    app.push.messages.add('Un’altra uscita');
    await tester.pumpAndSettle();
    expect(find.text('Un’altra uscita'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.byType(ForegroundNotice), findsNothing);
  });

  testWidgets('La versione dell’avviso viene dallo store e Non ora lo nasconde', (tester) async {
    phone(tester, size: const Size(320, 600), scale: 1.5);
    final store = UpdateStore(
      currentVersion: '1.0.0',
      dismissedFile: () async => throw StateError('Nessuna scrittura durante il test'),
    )..available = const AppRelease(version: '9.5.2', apkUrl: '', page: '');
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: cnsTheme(),
        home: UpdateScope(
          store: store,
          child: const Scaffold(body: UpdateBanner()),
        ),
      ),
    );
    expect(find.text('È uscita la versione 9.5.2 di CNS'), findsOneWidget);
    expect(find.text('Scarica'), findsOneWidget);
    await tap(tester, find.text('Non ora'));
    expect(store.showNotice, isFalse);
    expect(find.text('Scarica'), findsNothing);
  });

  testWidgets('320 px e testo 1.5 con tastiera, privacy, menu e finestra di uscita', (tester) async {
    phone(tester, size: const Size(320, 640), scale: 1.5);
    final app = TestApp();
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Privacy'));
    await tester.scrollUntilVisible(find.text('Elimina l’account dal web'), 300);
    await tester.pumpAndSettle();
    expect(find.text('Elimina l’account dal web').hitTestable(), findsOneWidget);
    await tap(tester, find.byTooltip('Indietro'));
    await tap(tester, find.text('Accedi con email e password'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 252);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'amico@example.com');
    await tester.enterText(find.byType(TextField).last, 'segreta1');
    await tap(tester, find.text('Accedi'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(CnsMenu), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Impostazioni'));
    await tap(tester, find.text('Esci dall’account'));
    expect(find.text('Uscire dall’account?'), findsOneWidget);
    await tap(tester, find.text('Annulla'));
    expect(app.account.user, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320 px e testo 1.5, dalle liste a ricerca, importazione, artista e foglio dal basso', (tester) async {
    phone(tester, size: const Size(320, 640), scale: 1.5);
    final app = TestApp();
    app.artistsBackend.put('capo', '1', {'nome': 'Artista con nome lungo', 'lista': Lists.recuperando});
    app.deezer.discographies['1'] = [release('Titolo della prima uscita', '2020-05-01', 'album')];
    await tester.pumpWidget(app.widget);
    await tap(tester, find.text('Accedi con Google'));
    await tap(tester, find.text('Importa da Deezer'));
    expect(find.text('Profilo Deezer'), findsOneWidget);
    await tap(tester, find.byTooltip('Indietro'));
    await tap(tester, find.text('Aggiungi un artista'));
    await tester.enterText(find.byType(TextField), 'Amy');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Amy Lee'), findsOneWidget);
    await tap(tester, find.byTooltip('Indietro'));
    await tap(tester, find.bySemanticsLabel('Recuperando, 1'));
    await tap(tester, find.text('Cosa ascolto adesso?'));
    await tap(tester, find.byTooltip('Apri Artista con nome lungo'));
    await tester.scrollUntilVisible(find.text('Togli dalle liste'), 300, scrollable: find.byType(Scrollable).first);
    await tap(tester, find.text('Togli dalle liste'));
    await tap(tester, find.text('Annulla'));
    expect(app.artistsBackend.writes, 0);
    expect(tester.takeException(), isNull);
  });
}
