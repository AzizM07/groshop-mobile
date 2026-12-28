import 'package:groshop/core/gs_icons.dart';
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
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x59FF8A00), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: Material(
          color: const Color(0xFFFF8A00),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              supplierBrowsing.value = true;
              context.go('/');
            },
            child: const SizedBox(
              height: 46,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(GsIcons.arrowLeft, size: 19, color: Colors.white), // RETOUR_BLANC_V107
                  SizedBox(width: 8),
                  Flexible(
                    child: Text('Retour à GROSHOP',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Color(0x2E000000), blurRadius: 2, offset: Offset(0, 1))])),
                  ),
                ],
              ),
            ),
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
                  Icon(GsIcons.arrowLeft, size: 18, color: Colors.white),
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
