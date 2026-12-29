import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../features/splash/splash_snow.dart' show isSnowSeason;

/// SNOW_CAP_V1 — couche de neige posée sur le bord d'une barre de recherche en pilule
/// (option A, comme sur le site), avec quelques flocons qui tombent JUSTE au-dessus
/// et disparaissent dans la neige. Aucun flocon dans la barre, 2 très légers dessous.
/// Active seulement du 15 décembre au 10 janvier. Ne gêne aucun toucher.
///
///   SnowCap(height: 46, child: maBarre)
class SnowCap extends StatefulWidget {
  const SnowCap({super.key, required this.child, required this.height, this.seed = 23});

  final Widget child;

  /// Hauteur de la barre (le bord arrondi suit un rayon de height / 2).
  final double height;
  final int seed;

  @override
  State<SnowCap> createState() => _SnowCapState();
}

class _Flake {
  _Flake(math.Random r, {required bool small})
      : x = r.nextDouble(),
        y0 = r.nextDouble(),
        size = small ? 2 + r.nextDouble() * 2.4 : 2.6 + r.nextDouble() * 3.4,
        period = 3.2 + r.nextDouble() * 3.5,
        sway = 1.4 + r.nextDouble() * 1.6,
        phase = r.nextDouble() * math.pi * 2;

  final double x, y0, size, period, sway, phase;
}

class _SnowCapState extends State<SnowCap> with SingleTickerProviderStateMixin {
  final bool _on = isSnowSeason();
  final _time = ValueNotifier<double>(0);
  Ticker? _ticker;
  late final List<_Flake> _fall, _spill;

  @override
  void initState() {
    super.initState();
    final r = math.Random(widget.seed);
    _fall = List.generate(10, (_) => _Flake(r, small: false));
    _spill = List.generate(2, (_) => _Flake(r, small: true));
    if (_on) _ticker = createTicker((e) => _time.value = e.inMicroseconds / 1e6);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = _ticker;
    if (t == null) return;
    final still = MediaQuery.of(context).disableAnimations;
    if (still && t.isActive) t.stop();
    if (!still && !t.isActive) t.start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return widget.child;
    // Pas de LayoutBuilder ici : la barre contient un texte animé, et chacune de ses images
    // obligeait à recalculer tout l'en-tête (défilement saccadé).
    return Stack(clipBehavior: Clip.none, children: [
        widget.child,
        // flocons : seulement au-dessus, ils disparaissent dans la neige
        Positioned(
          left: -12,
          right: -12,
          top: -46,
          height: 40,
          child: IgnorePointer(
            // RepaintBoundary : seuls les flocons sont redessinés, pas tout l'en-tête.
            child: RepaintBoundary(
              child: ClipRect(
                child: CustomPaint(size: Size.infinite, painter: _FlakePainter(_time, _fall, travel: 52, fromTop: true)),
              ),
            ),
          ),
        ),
        // couche de neige
        Positioned(
          left: 0,
          right: 0,
          top: -21,
          height: 48,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(size: Size.infinite, painter: _CapPainter(widget.height, widget.seed)),
            ),
          ),
        ),
        // 2 flocons très légers sous la barre
        Positioned(
          left: 0,
          right: 0,
          top: widget.height,
          height: 30,
          child: IgnorePointer(
            child: FractionallySizedBox(
              widthFactor: .8,
              child: RepaintBoundary(
                child: ClipRect(
                  child: CustomPaint(
                      size: Size.infinite, painter: _FlakePainter(_time, _spill, travel: 40, fromTop: false, opacity: .8)),
                ),
              ),
            ),
          ),
        ),
      ]);
  }
}

class _FlakePainter extends CustomPainter {
  _FlakePainter(this.time, this.flakes, {required this.travel, required this.fromTop, this.opacity = 1})
      : super(repaint: time);

  final ValueNotifier<double> time;
  final List<_Flake> flakes;
  final double travel;

  /// Les flocons apparaissent en fondu depuis le haut (ou le bas) de leur zone.
  final bool fromTop;
  final double opacity;

  /// Un pinceau par flocon, préparé une seule fois (dessiné autour de 0,0).
  late final List<Paint> _paints = [
    for (final f in flakes)
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: f.size < 2.6 ? _colors.map((k) => k.withValues(alpha: .75)).toList() : _colors,
          stops: _stops,
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: f.size / 2)),
  ];

  static const _colors = [Color(0xFFFFFFFF), Color(0xFFDDEAFB), Color(0xFFA9C6EC)];
  static const _stops = [0.30, 0.62, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    for (var i = 0; i < flakes.length; i++) {
      final f = flakes[i];
      final y = ((f.y0 + t / f.period) % 1.0) * (travel + 10) - 10;
      final x = f.x * size.width + math.sin(t * 2 * math.pi / f.sway + f.phase) * 3;
      final edge = (fromTop ? y : size.height - y) / (size.height * .4);
      final a = edge.clamp(0.0, 1.0) * opacity;
      if (a <= 0) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.drawCircle(Offset.zero, f.size / 2, _paints[i]..color = Color.fromRGBO(0, 0, 0, a));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _FlakePainter old) => old.flakes != flakes || old.travel != travel;
}

class _Bump {
  const _Bump(this.c, this.w, this.h);
  final double c, w, h;
}

/// Dessin de la couche : épaisseur en bosses douces, plus fine aux bouts, suit l'arrondi.
class _CapPainter extends CustomPainter {
  _CapPainter(this.barH, this.seed);

  final double barH;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final w = size.width;
    const top = 21.0;
    final radius = barH / 2;
    const left = 1.5;
    final right = w - 1.5;
    double yEdge(double px) {
      final cl = left + radius, cr = right - radius;
      final dx = px < cl ? cl - px : (px > cr ? px - cr : 0.0);
      return top + radius - math.sqrt(math.max(0.0, radius * radius - dx * dx));
    }

    final a = left + 2.5, b = right - 2.5;
    const n = 120;
    final nb = math.max(4, (w / 64).round());
    final big = List.generate(
        nb,
        (k) => _Bump(a + (b - a) * (k + .5) / nb + (rnd.nextDouble() - .5) * 22, 26 + rnd.nextDouble() * 30,
            (.5 + rnd.nextDouble() * .7) * 3));
    final small = List.generate((w / 12).round(),
        (_) => _Bump(a + rnd.nextDouble() * (b - a), 5 + rnd.nextDouble() * 8, .4 + rnd.nextDouble() * 1.1));
    double thick(double px) {
      final t = math.min(px - a, b - px);
      final fade = math.min(1.0, t / 22);
      var h = 4.2;
      for (final u in big) {
        final d = (px - u.c) / u.w;
        h += u.h * math.exp(-d * d * 2.2);
      }
      for (final u in small) {
        final d = (px - u.c) / u.w;
        h += u.h * math.exp(-d * d * 3);
      }
      return h * (0.2 + 0.8 * fade);
    }

    final lumps = [.2, .47, .76]
        .map((f) => _Bump(a + (b - a) * (f + (rnd.nextDouble() - .5) * .08), 8 + rnd.nextDouble() * 5,
            1.3 + rnd.nextDouble() * 1.1))
        .toList();
    double below(double px) {
      var y = 1.3;
      for (final u in lumps) {
        final d = (px - u.c) / u.w;
        y += u.h * math.exp(-d * d * 3);
      }
      return y;
    }

    final xs = List.generate(n + 1, (k) => a + (b - a) * k / n);
    final topPts = [for (final x in xs) Offset(x, yEdge(x) - thick(x))];
    final topLine = Path()..addPolygon(topPts, false);
    final body = Path()
      ..addPolygon([...topPts, for (final x in xs.reversed) Offset(x, yEdge(x) + below(x))], true);
    final box = body.getBounds();

    // ombre bleutée sous la neige
    canvas.drawPath(
      body.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0x808AB0E2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
    );
    // la neige
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDFEFF), Color(0xFFEDF3FC), Color(0xFFDAE6F7), Color(0xFFC2D6F1)],
          stops: [.1, .42, .72, 1],
        ).createShader(box),
    );
    // grain
    canvas.save();
    canvas.clipPath(body);
    final g1 = Paint()..color = const Color(0x55A9C6EC);
    final g2 = Paint()..color = const Color(0xAAFFFFFF);
    for (var k = 0; k < (w * 1.4).round(); k++) {
      final x = a + rnd.nextDouble() * (b - a);
      final y = box.top + rnd.nextDouble() * box.height;
      canvas.drawCircle(Offset(x, y), .3 + rnd.nextDouble() * .4, k.isEven ? g1 : g2);
    }
    canvas.restore();
    // bord du dessus
    canvas.drawPath(
      topLine,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFBFD5F1),
    );
    canvas.drawPath(
      topLine.shift(const Offset(0, 1.2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xF2FFFFFF),
    );
    // reflets
    final white = Paint()..color = const Color(0xE6FFFFFF);
    for (var k = 0; k < (w / 13).round(); k++) {
      final x = a + 6 + rnd.nextDouble() * (b - a - 12);
      final y = yEdge(x) - thick(x) * (.2 + rnd.nextDouble() * .65);
      canvas.drawCircle(Offset(x, y), .35 + rnd.nextDouble() * .6, white);
    }
  }

  @override
  bool shouldRepaint(covariant _CapPainter old) => old.barH != barH || old.seed != seed;
}
