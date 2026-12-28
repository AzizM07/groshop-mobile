import 'package:flutter/material.dart' hide Text;
import 'package:go_router/go_router.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:image_picker/image_picker.dart';

/// Galerie ou appareil photo, puis la recherche par image.
/// [medical] : cherche seulement dans GROSHOP Médical.
Future<void> pickSearchImage(BuildContext context, {bool medical = false}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        ListTile(
          leading: const Icon(GsIcons.images),
          title: const Text('Choisir dans la galerie'),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery),
        ),
        ListTile(
          leading: const Icon(GsIcons.camera),
          title: const Text('Prendre une photo'),
          onTap: () => Navigator.pop(ctx, ImageSource.camera),
        ),
        const SizedBox(height: 6),
      ]),
    ),
  );
  if (source == null) return;
  try {
    // 1600 px suffisent pour la recherche : envoi bien plus rapide qu'une photo entière.
    final x = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 1600, maxHeight: 1600);
    if (x == null || !context.mounted) return;
    context.push(medical ? '/visual-search?medical=1' : '/visual-search', extra: x.path);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d’ouvrir l’image.')));
    }
  }
}
