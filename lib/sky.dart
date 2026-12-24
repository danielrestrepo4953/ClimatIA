import 'dart:math';

import 'package:material_ui/material_ui.dart';

class Sky extends CustomPainter {
  final bool night, cloudy;
  Sky(this.night, this.cloudy);
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height, b = Offset.zero & s;
    final p = Paint();
    c.drawRect(
      b,
      p
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: night
              ? [const Color(0xff122d52), const Color(0xff605987)]
              : [
                  const Color(0xff125470),
                  cloudy ? const Color(0xff85adb7) : const Color(0xff4cb5b2),
                  const Color(0xffffc58d),
                ],
        ).createShader(b),
    );
    p.shader = null;
    final sun = Offset(w * .79, h * .34);
    c.drawCircle(sun, 69, p..color = Colors.white12);
    c.drawCircle(sun, 49, p..color = Colors.white12);
    c.drawCircle(
      sun,
      33,
      p..color = night ? Colors.white : const Color(0xffffe2a1),
    );
    if (night || cloudy) {
      for (int i = 0; i < 18; i++) {
        c.drawOval(
          Rect.fromCenter(
            center: Offset(
              w * (.58 + .39 * sin(i)),
              h * (.27 + .2 * cos(i * 3)),
            ),
            width: night ? 2 : 68,
            height: night ? 2 : 8,
          ),
          p..color = Colors.white38,
        );
      }
    }
    for (int j = 0; j < 3; j++) {
      final path = Path()..moveTo(0, h);
      for (int i = 0; i <= 60; i++) {
        final x = i / 60;
        path.lineTo(
          w * x,
          h *
              (.73 +
                  .088 * j +
                  .058 * sin(8 * x + 2 * j) +
                  .028 * sin(19 * x + j) +
                  .008 * cos(60 * x) -
                  .16 * x),
        );
      }
      path.lineTo(w, h);
      path.close();
      c.drawPath(
        path,
        p
          ..color = [
            const Color(0x80507580),
            const Color(0xff215568),
            const Color(0xff103748),
          ][j],
      );
    }
    c.drawPath(
      Path()
        ..moveTo(0, h * .89)
        ..quadraticBezierTo(w * .5, h * .92, w, h * .84)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      p..color = const Color(0xff176175),
    );
    for (int i = 0; i < 14; i++) {
      final x = w * (.77 + .08 * sin(i * 7));
      c.drawLine(
        Offset(x, h * .89 + i),
        Offset(x + i * 1.6, h * .89 + i),
        p..color = Colors.white24,
      );
    }
  }

  @override
  bool shouldRepaint(Sky old) => old.night != night || old.cloudy != cloudy;
}
