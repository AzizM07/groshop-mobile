// lib/features/settings/notification_prefs_screen.dart — GROSHOP mobile
// Choix des notifications reçues (GET/PUT /notifications/prefs/).
// Les notifications de commande et de messages sont toujours envoyées.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/api/api_client.dart';

class NotificationPrefsScreen extends ConsumerStatefulWidget {
  const NotificationPrefsScreen({super.key});
  @override
  ConsumerState<NotificationPrefsScreen> createState() => _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends ConsumerState<NotificationPrefsScreen> {
  static const _items = <(String, String, String)>[
    ('search_followup', 'Suivi de mes recherches', 'Un rappel quand de nouveaux produits correspondent à ce que vous cherchiez.'),
    ('cart_reminders', 'Panier', 'Un rappel si vous avez oublié des articles dans votre panier.'),
    ('viewed_reminders', 'Produits regardés', 'Un rappel pour un produit que vous avez consulté plusieurs fois.'),
    ('promos', 'Promotions', 'Quand un de vos favoris passe en promo.'),
  ];

  final Map<String, bool> _v = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Dio get _dio => ref.read(dioProvider);

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await _dio.get('/notifications/prefs/');
      if (r.statusCode != 200 || r.data is! Map) throw Exception('HTTP ${r.statusCode}');
      final m = Map<String, dynamic>.from(r.data as Map);
      for (final it in _items) {
        _v[it.$1] = m[it.$1] != false;
      }
    } catch (_) {
      _error = 'Impossible de charger vos préférences.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(String key, bool value) async {
    final before = _v[key] ?? true;
    setState(() => _v[key] = value);
    try {
      final r = await _dio.put('/notifications/prefs/', data: {key: value});
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    } catch (_) {
      if (!mounted) return;
      setState(() => _v[key] = before);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Échec de l’enregistrement. Réessayez.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Réessayer')),
                  ]),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    for (final it in _items)
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeColor: AppColors.primary,
                        title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(it.$3),
                        value: _v[it.$1] ?? true,
                        onChanged: (v) => _set(it.$1, v),
                      ),
                    const Divider(height: 32),
                    const Text(
                      'Les notifications de vos commandes et de vos messages sont toujours envoyées. '
                      'Nous n’envoyons jamais plus d’une notification par jour, ni entre 21 h 30 et 8 h 30.',
                      style: TextStyle(color: Color(0xFF6B7785), fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
    );
  }
}
