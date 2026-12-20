import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/discography_store.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
export '../widgets/artwork.dart';
import '../theme.dart';
import '../widgets/feedback.dart' show say;
export '../widgets/vinyl.dart' show BookmarkBar;

/// Gives the pages the discographies (and rebuilds them when one arrives).
class DiscographyScope extends InheritedNotifier<DiscographyStore> {
  const DiscographyScope({super.key, required DiscographyStore store, required super.child}) : super(notifier: store);

  static DiscographyStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DiscographyScope>()!.notifier!;
}

/// Whether the text is a web address (https or http). Links come from Firestore, from
/// Deezer and from backup files: anything else ("intent:", "tel:", "javascript:", …) is
/// never launched.
bool isWebLink(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null && uri.hasAuthority && (uri.scheme == 'https' || uri.scheme == 'http');
}

/// Opens a link in its app (Spotify, Deezer) or in the browser.
Future<void> openLink(BuildContext context, String url) async {
  final ok =
      isWebLink(url) &&
      await launchUrl(Uri.parse(url.trim()), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) say(context, 'Non riesco ad aprire il link.');
}

class MusicLinks extends StatelessWidget {
  const MusicLinks({super.key, required this.spotify, required this.deezer, this.store = 'Deezer'});
  final String spotify, deezer, store;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final (name, url) in [('Spotify', spotify), (store, deezer)])
        if (isWebLink(url))
          CnsButton(
            name,
            glyph: CnsGlyph.external,
            tone: ButtonTone.secondary,
            compact: true,
            onPressed: () => openLink(context, url),
          ),
    ],
  );
}

/// A heading of the artist page, as the h2 of the web app.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: CnsText.section),
  );
}

/// "15/11/2026 alle 16:05".
String dateTimeLabel(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final l = d.toLocal();
  return '${two(l.day)}/${two(l.month)}/${l.year} alle ${two(l.hour)}:${two(l.minute)}';
}
