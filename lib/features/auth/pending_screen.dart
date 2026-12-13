// lib/features/auth/pending_screen.dart — GROSHOP mobile
// Compte fournisseur en attente de validation (ou refusé). Remplace l'ancien écran « Stub ».
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/links.dart';
import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';

class PendingScreen extends ConsumerWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(authProvider).valueOrNull;
    final status = st?.supplier?.verificationStatus ?? 'pending';
    final rejected = status == 'rejected';

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(rejected ? Icons.highlight_off : Icons.hourglass_top_rounded,
                size: 72, color: rejected ? SavedColors.danger : SavedColors.orange),
            const SizedBox(height: 20),
            Text(rejected ? 'Dossier refusé' : 'Compte en cours de vérification',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(
              rejected
                  ? 'Votre dossier n’a pas pu être validé. Vérifiez vos documents et contactez-nous pour le corriger.'
                  : 'Notre équipe vérifie votre dossier. Vous serez prévenu dès que votre boutique est validée (en général sous 24 à 48 h).',
              textAlign: TextAlign.center,
              style: const TextStyle(color: SavedColors.mute, height: 1.45),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => ref.invalidate(authProvider),
              style: FilledButton.styleFrom(backgroundColor: SavedColors.orange, minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.refresh),
              label: const Text('Actualiser le statut'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => openExternal(context, '/supplier/verification'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Compléter mon dossier (site web)'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => context.push('/assistance'),
              child: const Text('Contacter l’assistance'),
            ),
            TextButton(
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
              child: const Text('Se déconnecter', style: TextStyle(color: SavedColors.danger)),
            ),
          ]),
        ),
      ),
    );
  }
}
