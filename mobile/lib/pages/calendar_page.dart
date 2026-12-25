import 'package:flutter/material.dart';

import '../data/news.dart';
import '../data/release_labels.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'novita_page.dart' show NewsScope, openNewsArtist;
import 'widgets.dart';

/// "Aggiungi al calendario": Google Calendar opens with the day already written, to be saved there.
class CalendarButton extends StatelessWidget {
  const CalendarButton(this.item, {super.key});
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final url = calendarUrl(item);
    if (url == null) return const SizedBox();
    return CnsButton(
      'Aggiungi al calendario',
      glyph: CnsGlyph.calendar,
      tone: ButtonTone.link,
      compact: true,
      onPressed: () => openLink(context, url),
    );
  }
}

/// The releases month by month: the announced ones first, then the ones already out.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final news = NewsScope.of(context);
    final (coming, out) = calendarOf(news.comingSoon(), news.novita, news.today);
    return Scaffold(
      appBar: const CnsAppBar('Calendario'),
      body: SafeArea(
        top: false,
        child: coming.isEmpty && out.isEmpty
            ? const Center(
                child: SingleChildScrollView(
                  child: PageStatus(
                    title: 'Il calendario è vuoto',
                    detail: 'Qui trovi le uscite annunciate e quelle nuove degli artisti in Controllare.',
                    vinyl: Vinyl(label: CnsColors.surface2),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                children: [
                  for (final (title, color, months) in [
                    ('In arrivo', CnsColors.aqua, coming),
                    ('Già uscite', CnsColors.textMuted, out),
                  ])
                    if (months.isNotEmpty) ...[
                      Eyebrow(title, color: color),
                      for (final MapEntry(key: month, value: items) in months.entries) ...[
                        SectionTitle(month),
                        for (final n in items) _Day(n, color: color, coming: months == coming),
                      ],
                      const SizedBox(height: 24),
                    ],
                ],
              ),
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(this.item, {required this.color, required this.coming});
  final NewsItem item;
  final Color color;
  final bool coming;

  @override
  Widget build(BuildContext context) {
    final (weekday, day, _) = dateTile(item.data);
    return InkWell(
      onTap: () => openNewsArtist(context, item.artistaId, item.artista),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            SizedBox(
              width: 40,
              child: Column(
                children: [
                  Text(day, style: CnsText.day.copyWith(color: color)),
                  Text(weekday.toUpperCase(), style: CnsText.count.copyWith(color: color)),
                ],
              ),
            ),
            ReleaseCover(url: item.copertina, kind: item.tipo),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(item.titolo, style: CnsText.button),
                  Text(item.artista, style: CnsText.caption),
                  if (coming) CalendarButton(item),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
