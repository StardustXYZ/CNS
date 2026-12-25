import 'dart:math' as math;

import 'package:flutter/material.dart';

enum CnsGlyph {
  mail,
  back,
  external,
  eye,
  hidden,
  warning,
  retry,
  download,
  add,
  bell,
  records,
  news,
  settings,
  check,
  skip,
  remove,
  copy,
  next,
  down,
  more,
  upTo,
  shuffle,
  undo,
  search,
  lock,
  edit,
  calendar,
}

/// Tracciati delle tavole, in coordinate 24 x 24.
class CnsIcon extends StatelessWidget {
  const CnsIcon(this.glyph, {super.key, this.size = 18, this.color, this.stroke = 2});

  final CnsGlyph glyph;
  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter(
      glyph,
      color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color!,
      stroke,
    ),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.glyph, this.color, this.stroke);
  final CnsGlyph glyph;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = stroke;
    final path = Path();
    void line(double x, double y, double u, double v) => path
      ..moveTo(x, y)
      ..lineTo(u, v);
    void ring(double x, double y, double r) => canvas.drawCircle(Offset(x, y), r, pen);
    void arc(double r, double x, double y, {bool clockwise = true, bool large = false}) {
      path.arcToPoint(Offset(x, y), radius: Radius.circular(r), clockwise: clockwise, largeArc: large);
    }

    void box(double x, double y, double w, double h) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(2)), pen);

    switch (glyph) {
      case CnsGlyph.mail:
        box(3, 5, 18, 14);
        path
          ..moveTo(3, 7)
          ..lineTo(12, 13)
          ..lineTo(21, 7);
      case CnsGlyph.back:
        path
          ..moveTo(15, 18)
          ..lineTo(9, 12)
          ..lineTo(15, 6);
      case CnsGlyph.next:
        path
          ..moveTo(9, 18)
          ..lineTo(15, 12)
          ..lineTo(9, 6);
      case CnsGlyph.down:
        path
          ..moveTo(6, 9)
          ..lineTo(12, 15)
          ..lineTo(18, 9);
      case CnsGlyph.more:
        for (final x in [5.0, 12.0, 19.0]) {
          canvas.drawCircle(Offset(x, 12), 2.4, Paint()..color = color);
        }
      case CnsGlyph.upTo:
        line(5, 4, 5, 20);
        line(9, 12, 20, 12);
        path
          ..moveTo(16, 8)
          ..lineTo(20, 12)
          ..lineTo(16, 16);
      case CnsGlyph.shuffle:
        path
          ..moveTo(16, 3)
          ..lineTo(21, 3)
          ..lineTo(21, 8);
        line(4, 20, 21, 3);
        path
          ..moveTo(21, 16)
          ..lineTo(21, 21)
          ..lineTo(16, 21);
        line(15, 15, 21, 21);
        line(4, 4, 9, 9);
      case CnsGlyph.undo:
        path
          ..moveTo(9, 14)
          ..lineTo(4, 9)
          ..lineTo(9, 4);
        line(4, 9, 15, 9);
        arc(5, 15, 19);
        path.lineTo(12, 19);
      case CnsGlyph.external:
        line(7, 17, 17, 7);
        path
          ..moveTo(8, 7)
          ..lineTo(17, 7)
          ..lineTo(17, 16);
      case CnsGlyph.eye:
        path
          ..moveTo(3, 12)
          ..cubicTo(3, 12, 6.5, 6, 12, 6)
          ..cubicTo(17.5, 6, 21, 12, 21, 12)
          ..cubicTo(21, 12, 17.5, 18, 12, 18)
          ..cubicTo(6.5, 18, 3, 12, 3, 12)
          ..close();
        ring(12, 12, 3);
      case CnsGlyph.hidden:
        line(3, 3, 21, 21);
        path.moveTo(10.6, 6.1);
        arc(9.8, 12, 6);
        path.cubicTo(17.5, 6, 21, 12, 21, 12);
        arc(16, 18.4, 15.2);
        path.moveTo(6.5, 7.5);
        arc(16, 3, 12, clockwise: false);
        path.cubicTo(3, 12, 6.5, 18, 12, 18);
        arc(9, 16, 17, clockwise: false);
        path.moveTo(10, 10);
        arc(3, 14, 14, clockwise: false);
      case CnsGlyph.warning:
        path
          ..moveTo(12, 4)
          ..lineTo(2.5, 20)
          ..lineTo(21.5, 20)
          ..close();
        line(12, 10, 12, 14);
        line(12, 17, 12, 17.1);
      case CnsGlyph.retry:
        path.moveTo(20, 11);
        arc(8, 6, 7, clockwise: false);
        path
          ..lineTo(4, 9)
          ..moveTo(4, 4)
          ..lineTo(4, 9)
          ..lineTo(9, 9)
          ..moveTo(4, 13);
        arc(8, 18, 17, clockwise: false);
        path
          ..lineTo(20, 15)
          ..moveTo(20, 20)
          ..lineTo(20, 15)
          ..lineTo(15, 15);
      case CnsGlyph.download:
        line(12, 3, 12, 15);
        path
          ..moveTo(7, 10)
          ..lineTo(12, 15)
          ..lineTo(17, 10);
        line(5, 21, 19, 21);
      case CnsGlyph.add:
        line(12, 5, 12, 19);
        line(5, 12, 19, 12);
      case CnsGlyph.bell:
        path.moveTo(6, 8);
        arc(6, 18, 8);
        path
          ..cubicTo(18, 15, 21, 17, 21, 17)
          ..lineTo(3, 17)
          ..cubicTo(3, 17, 6, 15, 6, 8)
          ..moveTo(10.3, 21);
        arc(1.94, 13.7, 21, clockwise: false);
      case CnsGlyph.records:
        ring(9, 12, 7);
        ring(9, 12, 2);
        path.moveTo(16, 5.5);
        arc(7, 16, 18.5);
        path.moveTo(19, 4);
        arc(9, 19, 20);
      case CnsGlyph.news:
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final p = Offset.fromDirection(a, i.isEven ? 9 : 6.4 * math.sqrt2);
          final q = p * (i.isEven ? 5 / 9 : 3.6 / 6.4);
          line(12 + p.dx, 12 + p.dy, 12 + q.dx, 12 + q.dy);
        }
      case CnsGlyph.settings:
        ring(12, 12, 3);
        // Un dente diagonale e uno diritto, ripetuti nei quattro quadranti.
        path.moveTo(19.4, 15);
        arc(1.7, 19.7, 16.8, clockwise: false);
        path.lineTo(19.8, 16.9);
        arc(2, 17, 19.7, large: true);
        path.lineTo(16.9, 19.6);
        arc(1.7, 15.1, 19.3, clockwise: false);
        arc(1.7, 14, 20.9, clockwise: false);
        path.lineTo(14, 21);
        arc(2, 10, 21);
        path.lineTo(10, 20.9);
        arc(1.7, 9, 19.4, clockwise: false);
        canvas.translate(12, 12);
        for (var i = 0; i < 4; i++) {
          canvas.drawPath(path.shift(const Offset(-12, -12)), pen);
          canvas.rotate(math.pi / 2);
        }
        return;
      case CnsGlyph.edit:
        path
          ..moveTo(4, 20)
          ..lineTo(5, 15)
          ..lineTo(16, 4)
          ..lineTo(20, 8)
          ..lineTo(9, 19)
          ..close();
      case CnsGlyph.calendar:
        path
          ..addRRect(RRect.fromLTRBR(4, 5, 20, 20, const Radius.circular(2)))
          ..moveTo(4, 10)
          ..lineTo(20, 10)
          ..moveTo(8, 3)
          ..lineTo(8, 6)
          ..moveTo(16, 3)
          ..lineTo(16, 6);
      case CnsGlyph.check:
        path
          ..moveTo(20, 6)
          ..lineTo(9, 17)
          ..lineTo(4, 12);
      case CnsGlyph.skip:
        path
          ..moveTo(5, 4)
          ..lineTo(15, 12)
          ..lineTo(5, 20)
          ..close();
        line(19, 5, 19, 19);
      case CnsGlyph.remove:
        line(3, 6, 21, 6);
        path
          ..moveTo(8, 6)
          ..lineTo(8, 4)
          ..lineTo(16, 4)
          ..lineTo(16, 6)
          ..moveTo(6, 6)
          ..lineTo(7, 21)
          ..lineTo(17, 21)
          ..lineTo(18, 6);
      case CnsGlyph.search:
        ring(11, 11, 7);
        line(21, 21, 16.7, 16.7);
      case CnsGlyph.lock:
        box(5, 11, 14, 10);
        path
          ..moveTo(8, 11)
          ..lineTo(8, 7);
        arc(4, 16, 7);
        path.lineTo(16, 11);
      case CnsGlyph.copy:
        box(9, 9, 12, 12);
        path.moveTo(5, 15);
        path.lineTo(5, 5);
        arc(2, 7, 3);
        path.lineTo(17, 3);
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(_IconPainter old) => glyph != old.glyph || color != old.color || stroke != old.stroke;
}
