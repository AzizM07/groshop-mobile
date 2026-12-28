import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../core/theme.dart';
import '../api/analytics_api.dart';
import '../api/api_client.dart';

/// Impressions et clics des produits sponsorisés par les fournisseurs
/// (POST /ads/track/, même format que le site) : envoyés par groupe, jamais bloquants.
class AdsTracker {
  AdsTracker(this._dio);
  final Dio _dio;
  final _queue = <Map<String, String>>[];
  final _seen = <String>{};
  Timer? _timer;

  void impression(String campaign) {
    if (campaign.isEmpty || !_seen.add(campaign)) return;
    _queue.add({'campaign': campaign, 'type': 'impression'});
    _timer ??= Timer(const Duration(seconds: 2), _flush);
  }

  void click(String campaign) {
    if (campaign.isEmpty) return;
    _queue.add({'campaign': campaign, 'type': 'click'});
    _flush();
  }

  Future<void> _flush() async {
    _timer?.cancel();
    _timer = null;
    if (_queue.isEmpty) return;
    final events = _queue.take(50).toList();
    _queue.removeRange(0, events.length);
    try {
      await _dio.post('/ads/track/', data: {'session_id': AnalyticsApi.sessionId, 'events': events});
    } catch (_) {}
  }
}

final adsTrackerProvider = Provider<AdsTracker>((ref) => AdsTracker(ref.read(dioProvider)));

/// Enveloppe d'une carte sponsorisée : étiquette « Sponsorisé », et vue comptée
/// quand la carte reste au moins 1 seconde à l'écran.
class SponsoredWrap extends ConsumerStatefulWidget {
  final String campaignId;
  final Widget child;
  const SponsoredWrap({super.key, required this.campaignId, required this.child});

  @override
  ConsumerState<SponsoredWrap> createState() => _SponsoredWrapState();
}

class _SponsoredWrapState extends ConsumerState<SponsoredWrap> {
  Timer? _t;
  int _visible = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) => _check());
  }

  void _check() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero);
    final h = MediaQuery.sizeOf(context).height, w = MediaQuery.sizeOf(context).width;
    final midY = top.dy + box.size.height / 2, midX = top.dx + box.size.width / 2;
    final shown = TickerMode.of(context) && midY > 0 && midY < h && midX > 0 && midX < w;
    _visible = shown ? _visible + 1 : 0;
    if (_visible >= 2) {
      _t?.cancel();
      ref.read(adsTrackerProvider).impression(widget.campaignId);
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        child: Stack(children: [
          widget.child,
          PositionedDirectional(
            top: 8,
            start: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xF0FFFFFF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFECEEF2)),
                ),
                child: Text('Sponsorisé',
                    style: AppTheme.body(size: 10.5, weight: FontWeight.w600, color: const Color(0xFF3D4157))
                        .copyWith(height: 1.2)),
              ),
            ),
          ),
        ]),
      );
}
