// Actions sur une commande fournisseur, partagées par la liste et l'écran détail :
// accepter, refuser (motif + message d'excuse), mettre en production, expédier, livrer.
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/network_error.dart';
import '../../data/api/supplier_api.dart';
import '../../data/models/supplier_models.dart';
import 'order_action_sheets.dart';

const orderStatusLabel = <String, String>{
  'pending': 'En attente',
  'confirmed': 'Confirmée',
  'in_production': 'En production',
  'shipped': 'Expédiée',
  'delivered': 'Livrée',
  'cancelled': 'Annulée',
};

const orderPaymentLabel = <String, String>{
  'cod': 'Paiement à la livraison',
  'd17': 'D17',
  'flouci': 'Flouci',
  'sobflous': 'Sobflous',
  'virement': 'Virement bancaire',
};

const orderDeliveryLabel = <String, String>{
  'groshop': 'Livraison GROSHOP',
  'supplier': 'Livraison par mes soins',
  'third_party': 'Transporteur tiers',
};

const orderCancelReasonLabel = <String, String>{
  'out_of_stock': 'Rupture de stock',
  'pricing_error': 'Erreur de prix',
  'unable_to_fulfill': 'Impossible à honorer',
  'buyer_request': "Demande de l'acheteur",
  'other': 'Autre',
};

/// Reste-t-il du temps pour répondre ? Négatif = en retard.
Duration? orderTimeLeft(SubOrder o, [DateTime? now]) {
  final by = o.respondBy;
  if (o.status != 'pending' || by == null) return null;
  return by.difference(now ?? DateTime.now());
}

bool orderIsOverdue(SubOrder o, [DateTime? now]) {
  if (o.status != 'pending') return false;
  final left = orderTimeLeft(o, now);
  return o.respondOverdue || (left != null && left.isNegative);
}

/// « 3 h 05 », « 45 min », « 2 j 4 h ».
String orderDurationText(Duration d) {
  final m = d.abs().inMinutes;
  if (m < 1) return '1 min';
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  if (h < 24) {
    final mm = m % 60;
    return mm == 0 ? '$h h' : '$h h ${mm.toString().padLeft(2, '0')}';
  }
  final days = h ~/ 24;
  final hh = h % 24;
  return hh == 0 ? '$days j' : '$days j $hh h';
}

/// Applique un changement de statut avec la bonne fenêtre. Renvoie true si la commande a changé.
Future<bool> changeOrderStatus(BuildContext context, WidgetRef ref, SubOrder o, String status) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));
  final wasPending = o.status == 'pending';
  var ok = false;

  if (status == 'shipped') {
    // Pas de choix de transporteur : la livraison est toujours faite par le fournisseur lui-même.
    try {
      await ref.read(supplierApiProvider).setOrderStatus(o.id, 'shipped', extra: const {'delivery_type': 'supplier'});
      ok = true;
      say('Commande expédiée.');
    } catch (e) {
      say(isNetworkError(e)
          ? 'Pas de connexion Internet. Statut non modifié.'
          : (e is SupplierApiError ? e.message : 'Échec du changement de statut.'));
    }
  } else if (status == 'cancelled') {
    ok = await showCancelOrderSheet(context, o, refuse: wasPending);
    if (ok) say(wasPending ? 'Commande refusée. Le client est prévenu.' : 'Commande annulée.');
  } else {
    try {
      await ref.read(supplierApiProvider).setOrderStatus(o.id, status);
      ok = true;
      say(status == 'confirmed' && wasPending
          ? 'Commande acceptée. Le client est prévenu.'
          : (status == 'delivered' ? 'Commande marquée livrée.' : 'Statut mis à jour.'));
    } catch (e) {
      say(isNetworkError(e)
          ? 'Pas de connexion Internet. Statut non modifié.'
          : (e is SupplierApiError ? e.message : 'Échec du changement de statut.'));
    }
  }
  ref.invalidate(supplierOrdersProvider);
  return ok;
}
