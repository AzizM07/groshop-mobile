import 'package:flutter/material.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:groshop/core/i18n/text.dart';

/// Vrai quand un fournisseur parcourt la boutique GROSHOP côté acheteur
/// (sinon le routeur le ramène toujours à son espace fournisseur).
final ValueNotifier<bool> supplierBrowsing = ValueNotifier<bool>(false);

/// Bouton « Retour à GROSHOP » (dashboard fournisseur).
class BackToBuyerButton extends StatelessWidget {
  const BackToBuyerButton({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            supplierBrowsing.value = true;
            context.go('/');
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFD9B0)),
            ),
            child: Row(children: [
              const Icon(Icons.storefront_outlined, size: 20, color: Color(0xFFFF8A00)),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Retour à GROSHOP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF16161D))),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF9CA3AF)),
            ]),
          ),
        ),
      );
}

/// Bandeau au-dessus de la barre acheteur : retour à l'espace fournisseur.
class SupplierBackBanner extends StatelessWidget {
  const SupplierBackBanner({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: supplierBrowsing,
        builder: (context, on, _) {
          if (!on) return const SizedBox.shrink();
          return Material(
            color: const Color(0xFFFF8A00),
            child: InkWell(
              onTap: () {
                supplierBrowsing.value = false;
                context.go('/supplier');
              },
              child: SizedBox(
                height: 40,
                child: Row(children: const [
                  SizedBox(width: 14),
                  Icon(Icons.arrow_back_rounded, size: 18, color: Colors.white),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Retour à mon espace fournisseur',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                  SizedBox(width: 14),
                ]),
              ),
            ),
          );
        },
      );
}
