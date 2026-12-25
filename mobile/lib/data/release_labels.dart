import 'artists.dart';
import 'discografia.dart';
import 'news.dart';
import 'segnalibro.dart';

const _months = [
  'gennaio',
  'febbraio',
  'marzo',
  'aprile',
  'maggio',
  'giugno',
  'luglio',
  'agosto',
  'settembre',
  'ottobre',
  'novembre',
  'dicembre',
];

String releaseDate(String iso, {bool yearOnly = false, DateTime? today}) {
  final date = DateTime.tryParse(iso);
  if (date == null) return 'data sconosciuta';
  if (yearOnly) return '${date.year}';
  final day = '${date.day} ${_months[date.month - 1].substring(0, 3)}';
  return date.year == today?.year ? day : '$day ${date.year}';
}

String comingDate(String iso, DateTime today) {
  final date = DateTime.tryParse(iso);
  if (date == null) return 'data sconosciuta';
  if (isoDay(today) == iso) return 'esce oggi';
  const days = ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'];
  return 'esce ${days[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';
}

/// Google Calendar with the day of a release already written, or null without a valid day.
String? calendarUrl(NewsItem n) {
  final day = DateTime.tryParse(n.data);
  if (day == null || isoDay(day) != n.data) return null;
  String plain(DateTime d) => isoDay(d).replaceAll('-', '');
  final next = DateTime(day.year, day.month, day.day + 1); // the end day is not included
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': 'Esce ${n.titolo} (${n.artista})',
    'dates': '${plain(day)}/${plain(next)}',
    'details': '${kinds[n.tipo]?.label ?? 'Uscita'} di ${n.artista}',
  }).toString();
}

/// Month ("dicembre 2026") -> its releases.
typedef Months = Map<String, List<NewsItem>>;

/// The announced releases from the first, and the ones already out from the last.
(Months, Months) calendarOf(List<NewsItem> coming, List<NewsItem> novita, DateTime today) {
  final now = isoDay(today);
  Months months(Iterable<NewsItem> list) {
    final out = <String, List<NewsItem>>{};
    for (final n in list) {
      final d = DateTime.tryParse(n.data);
      if (d != null) (out['${_months[d.month - 1]} ${d.year}'] ??= []).add(n);
    }
    return out;
  }

  final past = [for (final n in novita) if (n.data.compareTo(now) <= 0) n]
    ..sort((a, b) => a.data != b.data ? b.data.compareTo(a.data) : a.titolo.compareTo(b.titolo));
  return (months(coming), months(past));
}

/// "ven", "7", "mar" per il riquadro di un'uscita annunciata.
(String, String, String) dateTile(String iso) {
  final date = DateTime.tryParse(iso);
  if (date == null) return ('', '?', '');
  const days = ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'];
  return (days[date.weekday - 1], '${date.day}', _months[date.month - 1].substring(0, 3));
}

/// "3 feb alle 09:17", con l'anno se non è quello in corso.
String momentLabel(DateTime moment, DateTime today) {
  final d = moment.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${releaseDate(isoDay(d), today: today)} alle ${two(d.hour)}:${two(d.minute)}';
}

/// " del 2 febbraio" per la copia di sicurezza; vuoto se la data non si legge.
String backupDay(String iso, DateTime today) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final year = d.year == today.year ? '' : ' ${d.year}';
  return '${d.day == 8 || d.day == 11 ? ' dell’' : ' del '}${d.day} ${_months[d.month - 1]}$year';
}

String newsKey(NewsItem n, String name) => groupKey(Release(id: n.id, title: n.titolo, type: n.tipo), name);

/// Matching by artist and merged release key keeps a namesake out of the list preview too.
List<NewsItem> artistNews(SavedArtist a, NewsStore news) {
  final marks = a.fatte;
  return news.novita.where((n) => n.artistaId == a.id && marks[newsKey(n, a.nome)]?.state != notMine).toList();
}

String? tickLabel(Canzoni songs, ReleaseGroup g, int? total) {
  final count = songs[g.key]?.length ?? 0;
  if (count == 0) return null;
  if (total != null && total >= count) return '$count/$total canzoni';
  return count == 1 ? '1 canzone spuntata' : '$count canzoni spuntate';
}
