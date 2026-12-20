import 'package:flutter/material.dart';

import '../theme.dart';

Widget _picture(String url, double size, Widget fallback) => SizedBox.square(
  dimension: size,
  child: url.isEmpty
      ? fallback
      : Image.network(
          url,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => fallback,
          frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
        ),
);

class ArtistPhoto extends StatelessWidget {
  const ArtistPhoto({super.key, required this.url, this.name = '', this.size = 48});
  final String url, name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => w.characters.first).join().toUpperCase();
    final index = name.runes.fold(0, (a, b) => a + b) % CnsColors.portraits.length;
    return ExcludeSemantics(
      child: ClipOval(
        child: _picture(
          url,
          size,
          Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CnsColors.portraits[index],
              border: Border.all(width: 2, color: Colors.white.withAlpha(15)),
            ),
            child: letters.isEmpty
                ? Icon(Icons.mic, size: size * .5, color: CnsColors.textMuted)
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      letters,
                      textScaler: TextScaler.noScaling,
                      style: CnsText.initials.copyWith(
                        fontSize: (size * .35).roundToDouble(),
                        color: CnsColors.text.withAlpha(217),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class ReleaseCover extends StatelessWidget {
  const ReleaseCover({super.key, required this.url, this.kind = 'album', this.size = 56});
  final String url, kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = CnsColors.kinds[kind] ?? CnsColors.textMuted;
    final radius = BorderRadius.circular((size * .11).roundToDouble().clamp(6, 20));
    return ClipRRect(
      borderRadius: radius,
      child: _picture(
        url,
        size,
        Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: color.withAlpha(0x55)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color.withAlpha(0x33), color.withAlpha(0x10)],
            ),
          ),
          child: Container(
            width: size * .47,
            height: size * .47,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color.withAlpha(0x88), width: 1.5),
            ),
            child: Container(
              width: size * .1,
              height: size * .1,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
