// lib/features/auth/pending_screen.dart — GROSHOP mobile
// Compte fournisseur connecté, mais sa boutique n'a pas pu être chargée (réseau).
import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../state/auth_provider.dart';
import '../../widgets/saved_list_kit.dart';

class PendingScreen extends ConsumerWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(GsIcons.wifiOff, size: 60, color: SavedColors.orange),
            const SizedBox(height: 20),
            const Text('Votre boutique ne se charge pas',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            const Text('Vérifiez votre connexion puis réessayez.',
                textAlign: TextAlign.center, style: TextStyle(color: SavedColors.mute, height: 1.45)),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => ref.read(authProvider.notifier).refreshMe(),
              style: FilledButton.styleFrom(backgroundColor: SavedColors.orange, minimumSize: const Size.fromHeight(48)),
              icon: const Icon(GsIcons.refreshCw),
              label: const Text('Réessayer'),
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
