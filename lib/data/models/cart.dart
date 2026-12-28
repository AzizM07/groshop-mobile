double _d(v) => v == null ? 0.0 : double.tryParse(v.toString()) ?? 0.0;
int _i(v) => v == null ? 0 : int.tryParse(v.toString().split('.').first) ?? 0;

class CartSupplier {
  final String? id, name, slug, logoUrl;
  const CartSupplier({this.id, this.name, this.slug, this.logoUrl});
  factory CartSupplier.fromJson(Map j) => CartSupplier(
        id: j['id'] == null ? null : '${j['id']}',
        name: j['name'], slug: j['slug'], logoUrl: j['logo_url']);
}

class CartItem {
  final String id, productId;
  final String name;
  final String? imageUrl, unit, variantName;
  final int quantity, moq;
  final double unitPrice, oldPrice;
  final int? deliveryDays;
  final CartSupplier? supplier;

  /// Livraison calculée par le serveur (orders/shipping.py). null = inconnue.
  final double? shipping;
  final bool usesStoreForfait;
  final double storeFlat;
  final double? storeFreeOver;

  const CartItem({
    required this.id, required this.productId, required this.name,
    this.imageUrl, this.unit, this.variantName,
    this.quantity = 1, this.moq = 1, this.unitPrice = 0, this.oldPrice = 0,
    this.deliveryDays, this.supplier,
    this.shipping, this.usesStoreForfait = false, this.storeFlat = 0, this.storeFreeOver,
  });

  CartItem withQuantity(int q) => CartItem(
        id: id, productId: productId, name: name, imageUrl: imageUrl, unit: unit, variantName: variantName,
        quantity: q, moq: moq, unitPrice: unitPrice, oldPrice: oldPrice, deliveryDays: deliveryDays, supplier: supplier,
        shipping: shipping, usesStoreForfait: usesStoreForfait, storeFlat: storeFlat, storeFreeOver: storeFreeOver,
      );

  double get lineTotal => unitPrice * quantity;
  double get lineSavings => oldPrice > unitPrice ? (oldPrice - unitPrice) * quantity : 0;

  factory CartItem.fromJson(Map<String, dynamic> j) {
    final p = (j['product'] is Map) ? (j['product'] as Map).cast<String, dynamic>() : <String, dynamic>{};
    final variant = (j['variant_data'] is Map) ? (j['variant_data'] as Map) : null;
    final store = j['store_shipping'] is Map ? j['store_shipping'] as Map : null;
    final days = j['delivery_days'] ?? p['delivery_days'];
    return CartItem(
      id: '${j['id']}',
      productId: '${p['id'] ?? j['product_id'] ?? ''}',
      name: p['name'] ?? '',
      imageUrl: p['image_url'] ?? p['primary_image'],
      unit: p['unit'] ?? 'pièce',
      variantName: variant?['name'],
      quantity: _i(j['quantity']),
      moq: _i(p['moq']) == 0 ? 1 : _i(p['moq']),
      unitPrice: _d(j['unit_price_tnd']),
      oldPrice: _d(p['old_price_tnd']),
      deliveryDays: days == null ? null : _i(days),
      shipping: j['shipping_tnd'] == null ? null : _d(j['shipping_tnd']),
      usesStoreForfait: j['uses_store_forfait'] == true && store != null,
      storeFlat: _d(store?['flat_tnd']),
      storeFreeOver: store?['free_over_tnd'] == null ? null : _d(store!['free_over_tnd']),
      supplier: (p['supplier'] is Map) ? CartSupplier.fromJson(p['supplier']) : null,
    );
  }
}

/// Livraison d'une boutique : même règle que le site et que le serveur.
/// forfait (une fois, offert à partir d'un montant) + frais propres des articles.
class ShopShipping {
  double subtotal = 0, own = 0, flat = 0;
  double? freeOver;
  bool usesForfait = false;

  bool get _free => freeOver != null && subtotal >= freeOver!;
  double get forfait => usesForfait && !_free ? flat : 0;
  double get remaining => usesForfait && freeOver != null && !_free ? freeOver! - subtotal : 0;
  double get total => forfait + own;
}

class CartShipping {
  final Map<String, ShopShipping> shops;
  final bool known;
  const CartShipping(this.shops, this.known);

  double get total => shops.values.fold(0, (s, g) => s + g.total);
  static String keyOf(CartItem i) => i.supplier?.id ?? 'unknown';

  factory CartShipping.of(Iterable<CartItem> items) {
    final shops = <String, ShopShipping>{};
    var known = true;
    for (final i in items) {
      final g = shops.putIfAbsent(keyOf(i), ShopShipping.new);
      g.subtotal += i.lineTotal;
      if (i.shipping == null) {
        known = false;
      } else {
        g.own += i.shipping!;
      }
      if (i.usesStoreForfait) {
        g
          ..usesForfait = true
          ..flat = i.storeFlat
          ..freeOver = i.storeFreeOver;
      }
    }
    return CartShipping(shops, known);
  }
}
