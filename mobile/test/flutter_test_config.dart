import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Misura i testi con gli stessi caratteri del telefono, anche a 320 px.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final inter = FontLoader('Inter');
  for (final weight in [400, 500, 600, 700]) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  final titles = FontLoader('Bricolage Grotesque');
  for (final weight in [600, 700, 800]) {
    titles.addFont(rootBundle.load('assets/fonts/BricolageGrotesque-$weight.ttf'));
  }
  await Future.wait([inter.load(), titles.load()]);
  await testMain();
}
