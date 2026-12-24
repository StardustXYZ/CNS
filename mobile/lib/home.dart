import 'dart:async';

import 'package:flutter/material.dart';

import 'data/artists.dart';
import 'data/notifications.dart';
import 'pages/artist_page.dart';
import 'pages/impostazioni_page.dart';
import 'pages/list_pages.dart';
import 'pages/novita_page.dart';
import 'widgets/feedback.dart';
import 'widgets/navigation.dart';

export 'widgets/navigation.dart' show cnsPages, novitaIndex, CnsMenu;

/// A tap on a home screen widget (cns://novita, cns://recuperando, cns://artista/{id}): kept
/// here until the app's pages are there (after the sign-in), then opened.
final widgetLink = ValueNotifier<Uri?>(null);

/// The app's frame: title bar, the pages side by side (swipe to move) and the bottom menu.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  final _pager = PageController();
  int _current = 0;
  int? _target; // the page the menu is moving to: the ones crossed on the way are not opened
  NotificationStore? _notifications;
  StreamSubscription<String>? _messages;
  Timer? _timer;
  OverlayEntry? _notice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = NotificationScope.of(context);
    // A widget opened the app before the lists arrived: its artist can be opened now
    if (widgetLink.value != null && ArtistsScope.of(context).state != LoadState.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openLink());
    }
    if (_notifications == store) return;
    _messages?.cancel();
    _notifications = store;
    _messages = store?.foreground.listen(_showNotice);
  }

  void _hideNotice() {
    _timer?.cancel();
    _notice?.remove();
    _notice?.dispose();
    _notice = null;
  }

  void _showNotice(String text) {
    _hideNotice();
    final notice = _notice = OverlayEntry(
      builder: (_) => ForegroundNotice(
        text: text,
        onOpen: () {
          _hideNotice();
          widgetLink.value = Uri.parse('cns://novita');
        },
      ),
    );
    Overlay.of(context).insert(notice);
    _timer = Timer(const Duration(seconds: 8), _hideNotice);
  }

  @override
  void initState() {
    super.initState();
    widgetLink.addListener(_openLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openLink());
  }

  @override
  void dispose() {
    widgetLink.removeListener(_openLink);
    _messages?.cancel();
    _hideNotice();
    _pager.dispose();
    super.dispose();
  }

  /// Opens what the tapped widget points to.
  void _openLink() {
    final uri = widgetLink.value;
    if (uri == null || !mounted) return;
    final artists = ArtistsScope.of(context);
    if (uri.host == 'artista' && artists.state == LoadState.loading) return; // see didChangeDependencies
    widgetLink.value = null;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    switch (uri.host) {
      case 'novita':
        _goTo(novitaIndex);
      case 'recuperando':
        _goTo(1);
      case 'artista' when uri.pathSegments.isNotEmpty:
        _goTo(1);
        if (artists.byId(uri.pathSegments.first) != null) {
          navigator.push(MaterialPageRoute(builder: (_) => ArtistPage(artistId: uri.pathSegments.first)));
        }
    }
  }

  /// Opens one page of the menu (also from the home screen widget).
  void goTo(int index) => _goTo(index);

  void _goTo(int index) {
    setState(() => _current = index);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pager.jumpToPage(index);
      return;
    }
    _target = index;
    _pager.animateToPage(index, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic).whenComplete(() {
      if (!mounted || _target != index) return;
      _target = null;
      // A finger may have stopped the movement halfway
      final page = _pager.page?.round() ?? index;
      if (page != _current) setState(() => _current = page);
    });
  }

  void _onPage(int index) {
    if (_target == null || _target == index) setState(() => _current = index);
  }

  @override
  Widget build(BuildContext context) {
    final artists = ArtistsScope.of(context);
    // How many artists in each list, on the menu (as the counters of the web menu)
    final news = NewsScope.of(context);
    final counts = [artists.count(Lists.controllare), artists.count(Lists.recuperando), news.unseen, 0];
    // With Novità open, the new ones count as seen (also the ones arriving meanwhile)
    if (_current == novitaIndex && news.unseen > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => news.markSeen());
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: PageView(
          controller: _pager,
          onPageChanged: _onPage,
          children: const [
            ArtistListPage(lista: Lists.controllare),
            ArtistListPage(lista: Lists.recuperando),
            NovitaPage(),
            ImpostazioniPage(),
          ],
        ),
      ),
      bottomNavigationBar: CnsMenu(selectedIndex: _current, counts: counts, onSelected: _goTo),
    );
  }
}
