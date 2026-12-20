import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'artists.dart';
import 'discografia.dart';
import 'discography_store.dart';
import 'news.dart';
import 'segnalibro.dart';

/// The two home screen widgets (android/app/src/main/kotlin/…/UltimeUsciteWidget.kt and
/// ProssimoWidget.kt) behind an interface, so the tests can do without Android.
abstract class WidgetBridge {
  Future<void> save(Map<String, String?> data);
  Future<void> refresh();

  /// The widget the app was opened from (cns://novita, cns://artista/{id}…), then the next taps.
  Future<Uri?> initialLink();
  Stream<Uri?> get links;
}

class HomeWidgetBridge implements WidgetBridge {
  static const _providers = ['it.stardustxyz.cns.UltimeUsciteWidget', 'it.stardustxyz.cns.ProssimoWidget'];

  @override
  Future<void> save(Map<String, String?> data) async {
    for (final e in data.entries) {
      await HomeWidget.saveWidgetData<String>(e.key, e.value);
    }
  }

  @override
  Future<void> refresh() async {
    for (final name in _providers) {
      await HomeWidget.updateWidget(qualifiedAndroidName: name);
    }
  }

  @override
  Future<Uri?> initialLink() => HomeWidget.initiallyLaunchedFromHomeWidget();

  @override
  Stream<Uri?> get links => HomeWidget.widgetClicked;
}

/// The rows of "Ultime uscite": title, "artist · kind" and kind (for the colour) of the last three Novità.
Map<String, String?> novitaRows(List<NewsItem> novita) => {
  'novita_testo': novita.isEmpty ? 'Nessuna novità per ora.' : null,
  for (var i = 0; i < 3; i++) ...{
    'novita_${i + 1}_titolo': novita.elementAtOrNull(i)?.titolo,
    'novita_${i + 1}_dettaglio': switch (novita.elementAtOrNull(i)) {
      null => null,
      final n => '${n.artista} · ${kinds[n.tipo]?.label ?? 'Uscita'}',
    },
    'novita_${i + 1}_tipo': novita.elementAtOrNull(i)?.tipo,
  },
};

/// The artist of "Prossimo da recuperare": the one in Recuperando listened to most recently
/// (where the last mark is), or the first by name.
SavedArtist? currentArtist(List<SavedArtist> recuperando) {
  SavedArtist? best;
  var bestTime = -1;
  for (final a in recuperando) {
    for (final m in a.fatte.values) {
      if (m.state != notMine && m.time > bestTime) {
        bestTime = m.time;
        best = a;
      }
    }
  }
  return best ?? (recuperando.isEmpty ? null : recuperando.first);
}

typedef NextText = ({String titolo, String dettaglio, String id, String tipo, int fatte, int totale});

/// What "Prossimo da recuperare" shows: title, detail, the artist to open, the kind and the bookmark.
/// Without a kind the widget draws the record instead of the cover.
NextText nextText(SavedArtist? artist, DiscoEntry? entry) {
  NextText only(String titolo, String dettaglio) =>
      (titolo: titolo, dettaglio: dettaglio, id: artist?.id ?? '', tipo: '', fatte: 0, totale: 0);
  if (artist == null) return only('Niente da recuperare', 'Aggiungi un artista a Recuperando.');
  if (entry == null || entry.state != LoadState.ok) {
    return only(artist.nome, 'Apri CNS per caricare la discografia.');
  }
  final queue = queueOf(groupReleases(entry.releases, artist.nome), artist.fatte, artist.tipiRecupero);
  final next = queue.next;
  if (queue.total == 0) return only('Niente da recuperare', artist.nome);
  if (next == null) return only('Discografia finita', artist.nome);
  return (
    titolo: next.main.title,
    dettaglio: '${artist.nome} · ${queue.done} di ${queue.total}',
    id: artist.id,
    tipo: next.kind,
    fatte: queue.done,
    totale: queue.total,
  );
}

/// Keeps the widgets up to date: when the Novità, the artists or a discography change, the
/// texts are written again (only if different) and Android redraws the widgets.
class WidgetSync {
  WidgetSync(this._bridge, this._news, this._artists, this._discos) {
    for (final source in [_news, _artists, _discos]) {
      source.addListener(_schedule);
    }
    _schedule();
  }

  final WidgetBridge _bridge;
  final NewsStore _news;
  final ArtistStore _artists;
  final DiscographyStore _discos;
  Timer? _timer;
  Map<String, String?>? _last;

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 1), _write); // many changes together: one write
  }

  Map<String, String?> texts() {
    final ready = _artists.state == LoadState.ok;
    final artist = ready ? currentArtist(_artists.inList(Lists.recuperando)) : null;
    final next = ready ? nextText(artist, artist == null ? null : _discos.ensure(artist.id)) : null;
    return {
      ...novitaRows(ready ? _news.novita : const []),
      if (!ready) 'novita_testo': null, // signed out: the widgets say to open CNS
      'prossimo_titolo': next?.titolo,
      'prossimo_dettaglio': next?.dettaglio,
      'prossimo_id': next?.id,
      'prossimo_tipo': next?.tipo,
      'prossimo_fatte': next == null ? null : '${next.fatte}',
      'prossimo_totale': next == null ? null : '${next.totale}',
    };
  }

  Future<void> _write() async {
    final data = texts();
    if (mapEquals(data, _last)) return;
    _last = data;
    try {
      await _bridge.save(data);
      await _bridge.refresh();
    } catch (err) {
      debugPrint('Widget non aggiornato: $err'); // not essential
    }
  }

  void dispose() {
    _timer?.cancel();
    for (final source in [_news, _artists, _discos]) {
      source.removeListener(_schedule);
    }
  }
}
