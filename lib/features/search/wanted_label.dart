import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';

import '../../core/theme.dart';

/// Rien trouvé : petit label animé vers « Je cherche » (même dessin que le site).
class WantedLabel extends StatefulWidget {
  final VoidCallback onTap;
  const WantedLabel({super.key, required this.onTap});

  @override
  State<WantedLabel> createState() => _WantedLabelState();
}

class _WantedLabelState extends State<WantedLabel> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Le mégaphone vibre un court instant à chaque tour.
  double get _shake {
    final t = (_c.value - .75) / .25;
    return t <= 0 ? 0 : math.sin(t * math.pi * 4) * .22 * (1 - t);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _Ring(_c),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 10, 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFF9A2E), Color(0xFFFF6F5E), Color(0xFFD94BE0)]),
                  ),
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, child) => Transform.rotate(angle: _shake, child: child),
                    child: const Icon(GsIcons.megaphone, size: 20, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 11),
                Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text("Recevez jusqu'à 5 prix",
                        style: AppTheme.body(size: 16, weight: FontWeight.w600, color: const Color(0xFF2A2D34))),
                    Text('Publiez-le dans « Je cherche »', style: AppTheme.body(size: 13, color: const Color(0xFF5C616A))),
                  ]),
                ),
                const SizedBox(width: 11),
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFF1E3)),
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, child) =>
                        Transform.translate(offset: Offset(1.5 - 1.5 * math.cos(_c.value * math.pi * 6), 0), child: child),
                    child: const Icon(GsIcons.arrowRight, size: 17, color: Color(0xFFFF8A00)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fond blanc, ombre légère et contour orange, rose et violet qui tourne.
class _Ring extends CustomPainter {
  final Animation<double> turn;
  _Ring(this.turn) : super(repaint: turn);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(size.height / 2));
    canvas.drawRRect(
        shape.shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0x26D94BE0)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    canvas.drawRRect(shape, Paint()..color = Colors.white);
    canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = SweepGradient(
            colors: const [Color(0xFFFF8A00), Color(0xFFFF6F5E), Color(0xFFD94BE0), Color(0xFFFFC36B), Color(0xFFFF8A00)],
            transform: GradientRotation(turn.value * 2 * math.pi),
          ).createShader(rect));
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}
