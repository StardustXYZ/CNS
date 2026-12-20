import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/deezer.dart';
import '../theme.dart';
import '../widgets/feedback.dart' show say;
import 'account_pages.dart' show attempt;
import 'list_pages.dart' show ArtistsScope;
import '../widgets/icons.dart';
import 'widgets.dart';

/// "Ti potrebbero piacere": the artists Deezer considers similar, with the + to add them.
/// The ones already in a list are left out.
class RelatedArtists extends StatelessWidget {
  const RelatedArtists({super.key, required this.artistId});

  final String artistId;

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    return FutureBuilder<List<DeezerArtist>>(
      future: DiscographyScope.of(context).related(artistId),
      builder: (context, snap) {
        if (snap.hasError) return const SizedBox(); // not essential: the page works without it
        final found = [
          for (final a in snap.data ?? const <DeezerArtist>[])
            if (store.byId(a.id) == null) a,
        ];
        if (snap.hasData && found.isEmpty) return const SizedBox();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Ti potrebbero piacere'),
            SizedBox(
              height: 128 + MediaQuery.textScalerOf(context).scale(40),
              child: !snap.hasData
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: found.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => _Similar(artist: found[i]),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Similar extends StatelessWidget {
  const _Similar({required this.artist});

  final DeezerArtist artist;

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    return SizedBox(
      width: 80,
      child: Column(
        children: [
          ArtistPhoto(url: artist.picture, name: artist.name, size: 64),
          const SizedBox(height: 4),
          Text(
            artist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CnsText.pill,
          ),
          SizedBox.square(
            dimension: 48,
            child: PopupMenuButton<String>(
              tooltip: 'Aggiungi ${artist.name}',
              onSelected: (lista) async {
                if (await attempt(context, () => store.add(artist, lista)) && context.mounted) {
                  say(context, '${artist.name} aggiunto a ${Lists.labels[lista]}.');
                }
              },
              itemBuilder: (_) => [
                for (final lista in [Lists.controllare, Lists.recuperando])
                  PopupMenuItem(value: lista, child: Text('Aggiungi a ${Lists.labels[lista]}')),
              ],
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CnsColors.surface2,
                    border: Border.all(color: CnsColors.border),
                  ),
                  child: const CnsIcon(CnsGlyph.add, color: CnsColors.accent, size: 20),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
