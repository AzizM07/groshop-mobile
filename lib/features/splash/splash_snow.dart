import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// SPLASH_SNOW_V1 — neige du splash pour les fêtes.
///
/// Active seulement du 15 décembre au 10 janvier (date du téléphone) :
/// le reste de l'année, rien ne s'affiche et rien n'est à retoucher.
/// Si le téléphone a coupé les animations, les flocons restent immobiles.
bool isSnowSeason([DateTime? now]) {
  final d = now ?? DateTime.now();
  return (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 10);
}

/// true  = version 1 « Comme Claude » : flocons + tapis de neige en bas.
/// false = version 2 « Flocons seulement ».
const bool kSplashSnowDrift = true;

class SplashSnow extends StatefulWidget {
  const SplashSnow({super.key, this.drift = kSplashSnowDrift});

  final bool drift;

  @override
  State<SplashSnow> createState() => _SplashSnowState();
}

class _Flake {
  _Flake(math.Random r)
      : x = r.nextDouble(),
        y0 = r.nextDouble(),
        size = 3 + r.nextDouble() * 4.5,
        speed = 1 / (7 + r.nextDouble() * 7), // écrans par seconde
        swayPeriod = 1.8 + r.nextDouble() * 2,
        phase = r.nextDouble() * math.pi * 2;

  final double x, y0, size, speed, swayPeriod, phase;
}

class _SplashSnowState extends State<SplashSnow> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  late final List<_Flake> _flakes;

  @override
  void initState() {
    super.initState();
    final r = math.Random(7);
    _flakes = List.generate(30, (_) => _Flake(r));
    _ticker = createTicker((e) => _time.value = e.inMicroseconds / 1e6);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SnowPainter(_time, _flakes, widget.drift),
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.time, this.flakes, this.drift) : super(repaint: time);

  final ValueNotifier<double> time;
  final List<_Flake> flakes;
  final bool drift;

  static const _flakeColors = [Color(0xFFFFFFFF), Color(0xFFDDEAFB), Color(0xFFA9C6EC)];
  static const _flakeStops = [0.30, 0.62, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    // Toute première image : le téléphone n'a pas encore donné la taille de l'écran (0 x 0), rien à dessiner.
    if (size.isEmpty) return;
    final t = time.value;
    final h = size.height + 20;
    for (final f in flakes) {
      final y = ((f.y0 + t * f.speed) % 1.0) * h - 10;
      final x = f.x * size.width + math.sin(t * 2 * math.pi / f.swayPeriod + f.phase) * 6;
      final r = f.size / 2;
      final c = Offset(x, y);
      final paint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: f.size < 3.6
              ? _flakeColors.map((k) => k.withValues(alpha: 0.7)).toList()
              : _flakeColors,
          stops: _flakeStops,
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, paint);
    }
    if (drift) _paintDrift(canvas, size);
  }

  /// Tapis de neige en bas de l'écran (bosses douces + grains blancs).
  void _paintDrift(Canvas canvas, Size size) {
    const band = 90.0;
    final top = size.height - band;
    final r = math.Random(3);
    const n = 16;
    final pts = List.generate(n + 1, (k) {
      final x = size.width * k / n;
      final y = top + 38 + math.sin(k * 1.3) * 7 + r.nextDouble() * 8;
      return Offset(x, y);
    });
    final path = Path()
      ..moveTo(0, size.height + 2)
      ..lineTo(0, pts.first.dy);
    for (var k = 1; k < pts.length; k++) {
      final a = pts[k - 1], b = pts[k];
      path.quadraticBezierTo((a.dx + b.dx) / 2, math.min(a.dy, b.dy) - 6, b.dx, b.dy);
    }
    path
      ..lineTo(size.width, size.height + 2)
      ..close();

    final rect = Rect.fromLTWH(0, top, size.width, band);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF6FAFF), Color(0xFFE3EEFC), Color(0xFFD2E3F8)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
    // Contour très léger : la neige se voit sur le fond blanc.
    final edge = Path()..moveTo(0, pts.first.dy);
    for (var k = 1; k < pts.length; k++) {
      final a = pts[k - 1], b = pts[k];
      edge.quadraticBezierTo((a.dx + b.dx) / 2, math.min(a.dy, b.dy) - 6, b.dx, b.dy);
    }
    canvas.drawPath(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFC9DCF3),
    );
    // Grains de neige.
    final grain = Paint()..color = const Color(0xFFFFFFFF);
    final dark = Paint()..color = const Color(0x33A9C6EC);
    for (var k = 0; k < 140; k++) {
      final x = r.nextDouble() * size.width;
      final i = math.min(n - 1, math.max(0, (x / size.width * n).floor()));
      final yTop = pts[i].dy + (pts[i + 1].dy - pts[i].dy) * (x / size.width * n - i);
      final y = yTop + 4 + r.nextDouble() * (size.height - yTop - 4);
      canvas.drawCircle(Offset(x, y), 0.5 + r.nextDouble() * 0.9, k.isEven ? grain : dark);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => old.drift != drift || old.flakes != flakes;
}
