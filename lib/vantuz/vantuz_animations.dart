import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

/// The plunger pumping the internet through while the tunnel comes up.
class PlungerPump extends HookWidget {
  const PlungerPump({super.key, this.size = 128});

  final double size;

  @override
  Widget build(BuildContext context) {
    final pump = useAnimationController(duration: const Duration(milliseconds: 900));
    useEffect(() {
      pump.repeat();
      return null;
    }, const []);
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: pump,
        builder: (context, _) => CustomPaint(painter: _PlungerPainter(pump.value)),
      ),
    );
  }
}

class _PlungerPainter extends CustomPainter {
  _PlungerPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 128;
    canvas.scale(s);
    const cx = 64.0;
    const floorY = 104.0;

    // 0 at the top of the stroke, 1 pressed into the drain.
    final press = (1 - math.cos(2 * math.pi * t)) / 2;
    final squash = math.pow(press, 3).toDouble();
    final lift = 14 * (1 - press);

    // The drain: the clogged internet pipe.
    final drain = Rect.fromCenter(center: const Offset(cx, floorY + 2), width: 92, height: 16);
    canvas.drawOval(
      drain,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF0B1024), Color(0xFF1E2A5A)],
        ).createShader(drain),
    );
    canvas.drawOval(
      drain,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: .35),
    );

    // Internet bubbles pulled up by the suction.
    const colors = [Color(0xFF22D3EE), Colors.white, Color(0xFFFF4D8D), Color(0xFFA78BFA)];
    for (var i = 0; i < 9; i++) {
      final q = (t + i / 9) % 1;
      final side = i.isEven ? 1 : -1;
      final spread = 0.6 + 0.4 * math.sin(i * 1.7).abs();
      final pos = Offset(cx + side * (14 + 40 * q) * spread, floorY - 4 - 78 * q);
      canvas.drawCircle(
        pos,
        1.8 + 2.6 * (1 - q),
        Paint()..color = colors[i % colors.length].withValues(alpha: (1 - q) * .9),
      );
    }

    // Cup, squashed against the drain at the bottom of the stroke.
    final cupW = 70 * (1 + .28 * squash);
    final cupH = 34 * (1 - .32 * squash);
    final cupBottom = floorY - lift;
    final cupTop = cupBottom - cupH;
    final cup = Path()
      ..moveTo(cx - 12, cupTop)
      ..cubicTo(cx - 12, cupTop, cx - cupW / 2 - 2, cupTop + cupH * .3, cx - cupW / 2, cupBottom - 4)
      ..quadraticBezierTo(cx - cupW / 2, cupBottom, cx - cupW / 2 + 6, cupBottom)
      ..lineTo(cx + cupW / 2 - 6, cupBottom)
      ..quadraticBezierTo(cx + cupW / 2, cupBottom, cx + cupW / 2, cupBottom - 4)
      ..cubicTo(cx + cupW / 2 + 2, cupTop + cupH * .3, cx + 12, cupTop, cx + 12, cupTop)
      ..close();
    final cupRect = Rect.fromLTRB(cx - cupW / 2, cupTop, cx + cupW / 2, cupBottom);

    // Handle.
    const handleLength = 64.0;
    final handle = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 6, cupTop - handleLength, 12, handleLength + 6),
      const Radius.circular(6),
    );
    final handlePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Colors.white, Color(0xFFC7CFF2)],
      ).createShader(handle.outerRect);
    canvas.drawRRect(handle, handlePaint);
    canvas.drawCircle(Offset(cx, cupTop - handleLength), 9, handlePaint);

    canvas.drawPath(
      cup,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF8A7A), Color(0xFFFF4D6D), Color(0xFFD61F5C)],
        ).createShader(cupRect),
    );
    final rim = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - cupW / 2 - 5, cupBottom - 7, cx + cupW / 2 + 5, cupBottom + 1),
      const Radius.circular(4),
    );
    canvas.drawRRect(rim, Paint()..color = const Color(0xFFB0174D));
    canvas.drawArc(
      Rect.fromLTWH(cx - cupW / 2 + 8, cupTop + 6, cupW * .5, cupH * 1.2),
      math.pi * 1.05,
      math.pi * .35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: .45),
    );
  }

  @override
  bool shouldRepaint(_PlungerPainter old) => old.t != t;
}

/// The Spanish flag waving on a pole: shown while traffic goes through the primary server.
class WavingSpainFlag extends HookWidget {
  const WavingSpainFlag({super.key, this.width = 124});

  final double width;

  @override
  Widget build(BuildContext context) {
    final wave = useAnimationController(duration: const Duration(milliseconds: 1600));
    useEffect(() {
      wave.repeat();
      return null;
    }, const []);
    return SizedBox(
      width: width,
      height: width * .86,
      child: AnimatedBuilder(
        animation: wave,
        builder: (context, _) => CustomPaint(painter: _FlagPainter(wave.value)),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  _FlagPainter(this.t);

  final double t;

  static const _red = Color(0xFFC60B1E);
  static const _yellow = Color(0xFFFFC400);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 124;
    canvas.scale(s);

    // Pole.
    const poleX = 16.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(poleX - 2, 8, 4, 98), const Radius.circular(2)),
      Paint()..color = Colors.white.withValues(alpha: .9),
    );
    canvas.drawCircle(const Offset(poleX, 7), 4.5, Paint()..color = Colors.white);

    // Cloth, drawn as thin vertical slices that ride a travelling wave.
    const left = poleX + 2;
    const top = 12.0;
    const w = 96.0;
    const h = 62.0;
    const slices = 48;
    for (var i = 0; i < slices; i++) {
      final x = i * w / slices;
      final u = x / w;
      final phase = 2 * math.pi * (u * 1.3 - t);
      final dy = 6 * u * math.sin(phase);
      final shade = .16 * u * math.cos(phase);
      final sx = left + x;
      const sw = w / slices + .7;
      canvas
        ..drawRect(Rect.fromLTWH(sx, top + dy, sw, h / 4), Paint()..color = _red)
        ..drawRect(Rect.fromLTWH(sx, top + dy + h / 4, sw, h / 2), Paint()..color = _yellow)
        ..drawRect(Rect.fromLTWH(sx, top + dy + h * 3 / 4, sw, h / 4), Paint()..color = _red);
      // Simplified coat of arms in the yellow band.
      if (u > .2 && u < .34) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(sx, top + dy + h * .36, sw, h * .28), const Radius.circular(1)),
          Paint()..color = const Color(0xFFAD1519),
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(sx, top + dy, sw, h),
        Paint()..color = (shade > 0 ? Colors.white : Colors.black).withValues(alpha: shade.abs()),
      );
    }
  }

  @override
  bool shouldRepaint(_FlagPainter old) => old.t != t;
}

/// The plunger hammering a parody "РКН" badge: shown while a whitelist server carries the traffic.
class PlungerVsRkn extends HookWidget {
  const PlungerVsRkn({super.key, this.size = 132});

  final double size;

  @override
  Widget build(BuildContext context) {
    final hit = useAnimationController(duration: const Duration(milliseconds: 1100));
    useEffect(() {
      hit.repeat();
      return null;
    }, const []);
    return SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: hit,
        builder: (context, _) => CustomPaint(painter: _RknPainter(hit.value)),
      ),
    );
  }
}

class _RknPainter extends CustomPainter {
  _RknPainter(this.t);

  final double t;

  static const _impact = .55;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 128);
    const cx = 64.0;
    const badgeTop = 70.0;

    // Wind up slowly, slam fast, bounce back.
    final double drop;
    if (t < .4) {
      drop = -10 * Curves.easeOut.transform(t / .4); // lift
    } else if (t < _impact) {
      drop = -10 + 10 * Curves.easeIn.transform((t - .4) / (_impact - .4)); // slam
    } else {
      drop = -6 * Curves.easeOut.transform(((t - _impact) / (1 - _impact)).clamp(0, 1)); // recoil
    }
    final sinceHit = t >= _impact ? (t - _impact) / (1 - _impact) : 1.0;
    final shock = (1 - sinceHit).clamp(0.0, 1.0);

    // Badge: squashed and shaken by the hit.
    final squash = .22 * shock * shock;
    final shake = math.sin(sinceHit * math.pi * 6) * 3 * shock;
    canvas.save();
    canvas.translate(cx + shake, 112);
    canvas.scale(1 + squash * .6, 1 - squash);
    canvas.translate(-cx, -112);
    final badge = Path()
      ..moveTo(cx - 34, badgeTop)
      ..lineTo(cx + 34, badgeTop)
      ..lineTo(cx + 34, badgeTop + 22)
      ..quadraticBezierTo(cx + 34, badgeTop + 38, cx, badgeTop + 44)
      ..quadraticBezierTo(cx - 34, badgeTop + 38, cx - 34, badgeTop + 22)
      ..close();
    canvas.drawPath(
      badge,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B5BDB), Color(0xFF1E2F7A)],
        ).createShader(const Rect.fromLTWH(cx - 34, badgeTop, 68, 44)),
    );
    canvas.drawPath(
      badge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: .85),
    );
    final label = TextPainter(
      text: const TextSpan(
        text: 'РКН',
        style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(cx - label.width / 2, badgeTop + 9));
    // Cracks linger after each hit.
    if (t >= _impact) {
      final crack = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .8 * (1 - sinceHit * .6));
      canvas.drawPath(
        Path()
          ..moveTo(cx - 4, badgeTop)
          ..lineTo(cx - 9, badgeTop + 12)
          ..lineTo(cx - 3, badgeTop + 20)
          ..lineTo(cx - 12, badgeTop + 34)
          ..moveTo(cx - 9, badgeTop + 12)
          ..lineTo(cx - 20, badgeTop + 16)
          ..moveTo(cx + 6, badgeTop)
          ..lineTo(cx + 12, badgeTop + 14)
          ..lineTo(cx + 22, badgeTop + 18),
        crack,
      );
    }
    canvas.restore();

    // Impact stars.
    if (shock > 0) {
      for (var i = 0; i < 7; i++) {
        final a = -math.pi + i * math.pi / 6;
        final r = 26 + 22 * sinceHit;
        final p = Offset(cx + math.cos(a) * r * 1.3, badgeTop + 2 + math.sin(a) * r * .55);
        _star(canvas, p, 3.5 * shock + 1, i.isEven ? const Color(0xFFFFD43B) : Colors.white, shock);
      }
    }

    // The plunger, cup down on the badge.
    _drawPlunger(canvas, cx: cx, cupBottom: badgeTop + 1 + drop, squash: shock * .6, tilt: -.12 * (drop / -10));
  }

  void _star(Canvas canvas, Offset c, double r, Color color, double alpha) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final rr = i.isEven ? r : r * .4;
      final a = i * math.pi / 4 - math.pi / 2;
      final p = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = color.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(_RknPainter old) => old.t != t;
}

void _drawPlunger(Canvas canvas, {required double cx, required double cupBottom, double squash = 0, double tilt = 0}) {
  canvas.save();
  canvas.translate(cx, cupBottom);
  canvas.rotate(tilt);
  canvas.translate(-cx, -cupBottom);
  final cupW = 52 * (1 + .25 * squash);
  final cupH = 24 * (1 - .3 * squash);
  final cupTop = cupBottom - cupH;
  const handleLength = 46.0;
  final handle = RRect.fromRectAndRadius(
    Rect.fromLTWH(cx - 5, cupTop - handleLength, 10, handleLength + 5),
    const Radius.circular(5),
  );
  final handlePaint = Paint()
    ..shader = const LinearGradient(colors: [Colors.white, Color(0xFFC7CFF2)]).createShader(handle.outerRect);
  canvas.drawRRect(handle, handlePaint);
  canvas.drawCircle(Offset(cx, cupTop - handleLength), 7.5, handlePaint);
  final cup = Path()
    ..moveTo(cx - 9, cupTop)
    ..cubicTo(cx - 9, cupTop, cx - cupW / 2 - 2, cupTop + cupH * .3, cx - cupW / 2, cupBottom - 3)
    ..quadraticBezierTo(cx - cupW / 2, cupBottom, cx - cupW / 2 + 5, cupBottom)
    ..lineTo(cx + cupW / 2 - 5, cupBottom)
    ..quadraticBezierTo(cx + cupW / 2, cupBottom, cx + cupW / 2, cupBottom - 3)
    ..cubicTo(cx + cupW / 2 + 2, cupTop + cupH * .3, cx + 9, cupTop, cx + 9, cupTop)
    ..close();
  canvas.drawPath(
    cup,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFF8A7A), Color(0xFFFF4D6D), Color(0xFFD61F5C)],
      ).createShader(Rect.fromLTRB(cx - cupW / 2, cupTop, cx + cupW / 2, cupBottom)),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - cupW / 2 - 4, cupBottom - 5, cx + cupW / 2 + 4, cupBottom + 1),
      const Radius.circular(3),
    ),
    Paint()..color = const Color(0xFFB0174D),
  );
  canvas.restore();
}
