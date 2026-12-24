import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/deezer.dart' show isWebLink;
import '../data/discography_store.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
export '../data/deezer.dart' show isWebLink;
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

/// One choice of a menu from the bottom of the screen: icon, name and a short explanation.
class SheetOption extends StatelessWidget {
  const SheetOption(this.glyph, this.title, {super.key, this.hint, this.danger = false, required this.onTap});
  final CnsGlyph glyph;
  final String title;
  final String? hint;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger ? CnsColors.red : CnsColors.text;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            spacing: 14,
            children: [
              CnsIcon(glyph, size: 20, color: color),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: CnsText.choice.copyWith(color: color)),
                    if (hint != null) Text(hint!, style: CnsText.caption),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
