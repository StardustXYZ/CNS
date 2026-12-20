import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Marchio con due solchi, oppure disco con riflesso e puntina.
class Vinyl extends StatefulWidget {
  const Vinyl({super.key, this.size = 132, this.label = CnsColors.green, this.arm = false, this.spinning = false})
    : logo = false;
  const Vinyl.logo({super.key, this.size = 132}) : logo = true, label = CnsColors.green, arm = false, spinning = false;

  final double size;
  final Color label;
  final bool arm, spinning, logo;

  @override
  State<Vinyl> createState() => _VinylState();
}

class _VinylState extends State<Vinyl> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion();
  }

  @override
  void didUpdateWidget(Vinyl oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion();
  }

  void _motion() {
    if (widget.spinning && !MediaQuery.disableAnimationsOf(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.reset();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        RotationTransition(
          turns: _turn,
          child: CustomPaint(painter: _VinylPainter(widget.logo, widget.label)),
        ),
        if (widget.arm)
          Positioned(
            right: -13,
            top: -5,
            child: Transform.rotate(
              angle: 24 * math.pi / 180,
              alignment: Alignment.topCenter,
              child: Container(
                width: 5,
                height: 79,
                decoration: BoxDecoration(color: CnsColors.textMuted, borderRadius: BorderRadius.circular(3)),
              ),
            ),
          ),
      ],
    ),
  );
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter(this.logo, this.label);
  final bool logo;
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = size.center(Offset.zero);
    final paint = Paint();
    void disc(double radius, Color color) => canvas.drawCircle(center, radius, paint..color = color);
    if (logo) {
      final small = size.width < 40;
      disc(r, CnsColors.groove);
      disc(r - (small ? 1 : 9), CnsColors.disc);
      disc(r - (small ? 3 : 18), CnsColors.groove);
      disc(r - (small ? 5 : 26), CnsColors.disc);
      disc(small ? 5.5 : 27.5, label);
      disc(small ? 1.5 : 5.5, CnsColors.disc);
      return;
    }
    disc(r + 1, CnsColors.border);
    disc(r, CnsColors.disc);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = CnsColors.groove;
    for (double i = 3.5; i < r; i += 4) {
      canvas.drawCircle(center, i, paint);
    }
    const clear = Colors.transparent;
    final shine = CnsColors.text.withValues(alpha: 0.1);
    paint
      ..style = PaintingStyle.fill
      ..color = Colors.white
      ..shader = SweepGradient(
        colors: [clear, clear, shine, clear, clear, shine, clear, clear],
        stops: const [0, .1, .14, .2, .6, .64, .7, 1],
        transform: const GradientRotation(-70 * math.pi / 180),
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, r, paint);
    paint.shader = null;
    disc((size.width * .34).round() / 2, label);
    disc(4, CnsColors.background);
  }

  @override
  bool shouldRepaint(_VinylPainter old) => logo != old.logo || label != old.label;
}

/// La puntina bianca segna anche gli estremi 0% e 100%.
class BookmarkBar extends StatelessWidget {
  const BookmarkBar({super.key, required this.value, this.height = 6});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Segnalibro',
    value: '${(value * 100).round()}%',
    child: CustomPaint(size: Size(double.infinity, height + 12), painter: _BarPainter(value, height)),
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter(this.value, this.height);
  final double value, height;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint();
    final track = RRect.fromRectAndRadius(Rect.fromLTWH(0, 6, size.width, height), Radius.circular(height / 2));
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawColor(CnsColors.surface2, BlendMode.srcOver);
    pen.color = CnsColors.tick;
    for (double x = 6; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 6), Offset(x, 6 + height), pen);
    }
    final pos = size.width * value.clamp(0, 1);
    canvas.drawRect(Rect.fromLTWH(0, 6, pos, height), pen..color = CnsColors.accent);
    canvas.restore();
    final needle = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(pos, size.height / 2), width: height + 4, height: height + 10),
      const Radius.circular(3),
    );
    canvas.drawRRect(needle.inflate(2), pen..color = CnsColors.background);
    canvas.drawRRect(needle, pen..color = CnsColors.text);
  }

  @override
  bool shouldRepaint(_BarPainter old) => value != old.value || height != old.height;
}
