// Chiffres et note des produits d'un fournisseur (mêmes règles que le site et le serveur).
import 'package:flutter/foundation.dart';

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
int _i(dynamic v) => _d(v).round();

/// Période choisie : un raccourci ('7d', '30d'…) ou deux dates (aaaa-mm-jj).
@immutable
class PerfPeriod {
  final String? period, from, to;
  const PerfPeriod(this.period) : from = null, to = null;
  const PerfPeriod.dates(this.from, this.to) : period = null;

  Map<String, dynamic> get query => period != null ? {'period': period} : {'from': from, 'to': to};

  @override
  bool operator ==(Object o) => o is PerfPeriod && o.period == period && o.from == from && o.to == to;
  @override
  int get hashCode => Object.hash(period, from, to);
}

/// Un jeu de chiffres (total, période d'avant, ou un produit).
class PerfNumbers {
  final int views, visitors, seconds, likes, carts, messages, orders, units;
  final double sales;
  PerfNumbers.fromJson(Map m)
      : views = _i(m['views']),
        visitors = _i(m['visitors']),
        seconds = _i(m['seconds']),
        likes = _i(m['likes']),
        carts = _i(m['carts']),
        messages = _i(m['messages']),
        orders = _i(m['orders']),
        units = _i(m['units']),
        sales = _d(m['sales']);

  num operator [](String k) => switch (k) {
        'views' => views,
        'visitors' => visitors,
        'seconds' => seconds,
        'likes' => likes,
        'carts' => carts,
        'messages' => messages,
        'orders' => orders,
        'sales' => sales,
        _ => 0,
      };
}

class PerfRow {
  final String id, name, status;
  final String? image;
  final bool inStock;
  final int score;
  final PerfNumbers n;
  PerfRow.fromJson(Map m)
      : id = '${m['id']}',
        name = '${m['name'] ?? ''}',
        status = '${m['status'] ?? ''}',
        image = (m['image'] ?? '').toString().isEmpty ? null : m['image'].toString(),
        inStock = m['in_stock'] != false,
        score = _i(m['score']),
        n = PerfNumbers.fromJson(m);

  num operator [](String k) => k == 'score' ? score : n[k];
}

class PerfTable {
  final PerfNumbers totals;
  final PerfNumbers? previous;
  final List<PerfRow> rows;
  PerfTable.fromJson(Map m)
      : totals = PerfNumbers.fromJson(m['totals'] is Map ? m['totals'] as Map : const {}),
        previous = m['previous'] is Map ? PerfNumbers.fromJson(m['previous'] as Map) : null,
        rows = [for (final r in (m['results'] is List ? m['results'] as List : const []).whereType<Map>()) PerfRow.fromJson(r)];
}

/// Une note de l'équipe GROSHOP sur un produit.
class ProductNote {
  final String id, name, note;
  final String? image;
  ProductNote.fromJson(Map m)
      : id = '${m['id']}',
        name = '${m['name'] ?? ''}',
        note = '${m['note'] ?? ''}',
        image = (m['image_url'] ?? '').toString().isEmpty ? null : m['image_url'].toString();
}
