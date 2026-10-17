import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

enum VantuzMood { idle, connecting, connected, spain, failed }

/// Breathing aurora, rising sparks and a few lazy floating plungers.
class VantuzBackground extends StatefulWidget {
  const VantuzBackground({super.key, required this.mood, required this.accent});

  final VantuzMood mood;
  final Color accent;

  @override
  State<VantuzBackground> createState() => _VantuzBackgroundState();
}

class _VantuzBackgroundState extends State<VantuzBackground> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _clock = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  /// Seconds of "travel": runs faster while connecting, so the sparks warp instead of jumping.
  double _travel = 0;
  double _speed = 1;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      final target = widget.mood == VantuzMood.connecting ? 5.0 : 1.0;
      _speed += (target - _speed) * math.min(1, dt * 3);
      _travel += dt * _speed;
      _clock.value = elapsed.inMicroseconds / 1e6;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _clock,
        builder: (context, time, _) => Stack(
          fit: StackFit.expand,
          children: [
            _Aurora(time: time, accent: widget.accent, mood: widget.mood),
            CustomPaint(painter: _SparksPainter(time: time, travel: _travel, mood: widget.mood, accent: widget.accent)),
          ],
        ),
      ),
    );
  }
}

abstract class _C {
  static const indigo = Color(0xFF5B5BF7);
  static const magenta = Color(0xFFFF4D8D);
  static const cyan = Color(0xFF22D3EE);
  static const violet = Color(0xFFA78BFA);
  static const spainRed = Color(0xFFE11D2E);
  static const spainYellow = Color(0xFFFFC400);
}

class _Aurora extends StatelessWidget {
  const _Aurora({required this.time, required this.accent, required this.mood});

  final double time;
  final Color accent;
  final VantuzMood mood;

  @override
  Widget build(BuildContext context) {
    final t = time * 2 * math.pi / 16;
    final spain = mood == VantuzMood.spain;
    final energized = mood == VantuzMood.connected || spain;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final size = math.max(w, h) * .8;
        Widget blob(Color color, double x, double y, double scale, double alpha) {
          final d = size * scale;
          return Positioned(
            left: x * w - d / 2,
            top: y * h - d / 2,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)]),
              ),
            ),
          );
        }

        final breathe = 1 + .12 * math.sin(time * 1.3);
        return ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
          child: Stack(
            children: [
              blob(spain ? _C.spainRed : _C.indigo, .18 + .16 * math.sin(t), .2 + .1 * math.cos(t * 1.2), 1.0, .6),
              blob(spain ? _C.spainYellow : _C.magenta, .86 + .12 * math.cos(t * 1.3), .32 + .14 * math.sin(t * .9), .85, .5),
              blob(_C.cyan, .45 + .22 * math.sin(t * .7), .9 + .06 * math.cos(t * 1.1), .95, .45),
              blob(_C.violet, .1 + .1 * math.cos(t * .8), .7 + .1 * math.sin(t * 1.4), .7, .35),
              blob(accent, .5 + .05 * math.sin(t * 1.7), .42 + .04 * math.sin(t * 2), (energized ? .95 : .6) * breathe, .55),
            ],
          ),
        );
      },
    );
  }
}

class _Spark {
  _Spark(math.Random r)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      speed = .015 + r.nextDouble() * .035,
      size = .8 + r.nextDouble() * 2.2,
      sway = 6 + r.nextDouble() * 18,
      phase = r.nextDouble() * math.pi * 2,
      hue = r.nextInt(4);

  final double x;
  final double y;
  final double speed;
  final double size;
  final double sway;
  final double phase;
  final int hue;
}

class _Plunger {
  _Plunger(math.Random r)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      speed = .006 + r.nextDouble() * .01,
      size = 16 + r.nextDouble() * 14,
      spin = (r.nextBool() ? 1 : -1) * (.15 + r.nextDouble() * .35),
      phase = r.nextDouble() * math.pi * 2;

  final double x;
  final double y;
  final double speed;
  final double size;
  final double spin;
  final double phase;
}

final _sparks = List.generate(46, (i) => _Spark(math.Random(1000 + i)));
final _plungers = List.generate(6, (i) => _Plunger(math.Random(77 + i)));

class _SparksPainter extends CustomPainter {
  _SparksPainter({required this.time, required this.travel, required this.mood, required this.accent});

  final double time;
  final double travel;
  final VantuzMood mood;
  final Color accent;

  List<Color> get _palette => switch (mood) {
    VantuzMood.spain => const [_C.spainRed, _C.spainYellow, Colors.white, _C.spainYellow],
    VantuzMood.connected => [accent, Colors.white, accent, _C.cyan],
    VantuzMood.connecting => const [_C.cyan, _C.magenta, Colors.white, _C.violet],
    VantuzMood.failed => const [Color(0xFFF87171), Colors.white, Color(0xFFF87171), _C.violet],
    VantuzMood.idle => const [Colors.white, _C.indigo, _C.cyan, _C.violet],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final palette = _palette;
    final warp = mood == VantuzMood.connecting;

    for (final s in _sparks) {
      final y = 1.1 - ((s.y + travel * s.speed) % 1.2);
      final x = s.x * size.width + math.sin(time * .8 + s.phase) * s.sway;
      final twinkle = .35 + .65 * (.5 + .5 * math.sin(time * 2.2 + s.phase * 3));
      final color = palette[s.hue];
      final center = Offset(x, y * size.height);
      if (warp) {
        // Streaks while the plunger pumps: the internet rushing through.
        canvas.drawLine(
          center,
          center + Offset(0, 10 + s.size * 6),
          Paint()
            ..strokeWidth = s.size * .8
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: .5 * twinkle),
        );
      }
      canvas.drawCircle(center, s.size * 2.6, Paint()..color = color.withValues(alpha: .08 * twinkle));
      canvas.drawCircle(center, s.size, Paint()..color = color.withValues(alpha: .75 * twinkle));
    }

    for (final p in _plungers) {
      final y = 1.15 - ((p.y + travel * p.speed) % 1.3);
      final x = p.x * size.width + math.sin(time * .35 + p.phase) * 30;
      canvas.save();
      canvas.translate(x, y * size.height);
      canvas.rotate(time * p.spin + p.phase);
      _drawPlunger(canvas, p.size, Colors.white.withValues(alpha: .1));
      canvas.restore();
    }
  }

  void _drawPlunger(Canvas canvas, double s, Color color) {
    final paint = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-s * .07, -s * .55, s * .14, s * .6), Radius.circular(s * .07)),
      paint,
    );
    canvas.drawCircle(Offset(0, -s * .55), s * .1, paint);
    final cup = Path()
      ..moveTo(-s * .12, 0)
      ..quadraticBezierTo(-s * .45, s * .08, -s * .45, s * .32)
      ..lineTo(s * .45, s * .32)
      ..quadraticBezierTo(s * .45, s * .08, s * .12, 0)
      ..close();
    canvas.drawPath(cup, paint);
  }

  @override
  bool shouldRepaint(_SparksPainter old) => true;
}
