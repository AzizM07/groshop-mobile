import 'package:flutter/material.dart';

/// Pull-to-refresh neutre (gris foncé sur fond blanc) pour toutes les pages.
/// Remplace RefreshIndicator pour garder le même rendu partout.
class NeutralRefresh extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final double edgeOffset;
  const NeutralRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.edgeOffset = 0,
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        edgeOffset: edgeOffset,
        color: const Color(0xFF5C6773),
        backgroundColor: Colors.white,
        strokeWidth: 2.2,
        child: child,
      );
}
