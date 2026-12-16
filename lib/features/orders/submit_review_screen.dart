// lib/features/orders/submit_review_screen.dart — GROSHOP mobile
// Laisser un avis sur UNE ligne d'achat livrée (comme SubmitReviewPage.jsx sur le web).
//   extra = ligne de GET /orders/to-review/ :
//   { order_item_id, product_name, product_image, variant_id, … }
//   Envoi : POST /products/reviews/create/ { order_item_id, rating, comment, variant_id, photos[] }
//   Photos facultatives (6 max) : POST /products/upload-image/ puis URLs.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:groshop/core/app_image_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/api/api_client.dart';
import '../../widgets/saved_list_kit.dart';
import 'package:groshop/core/i18n/i18n.dart';

const _labels = ['', 'Très mauvais', 'Mauvais', 'Correct', 'Bien', 'Excellent'];
const _maxPhotos = 6;

class SubmitReviewScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? item;
  const SubmitReviewScreen({super.key, required this.item});
  @override
  ConsumerState<SubmitReviewScreen> createState() => _SubmitReviewScreenState();
}

class _SubmitReviewScreenState extends ConsumerState<SubmitReviewScreen> {
  int _rating = 0;
  final _comment = TextEditingController();
  final List<String> _photos = [];
  bool _uploading = false;
  bool _sending = false;
  String? _error;

  Dio get _dio => ref.read(dioProvider);

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final room = _maxPhotos - _photos.length;
    if (room <= 0 || _uploading) return;
    final picked = await ImagePicker().pickMultiImage(limit: room, imageQuality: 85, maxWidth: 1600);
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    for (final f in picked.take(room)) {
      try {
        final form = FormData.fromMap({'file': await MultipartFile.fromFile(f.path, filename: f.name)});
        final r = await _dio.post('/products/upload-image/',
            data: form, options: Options(sendTimeout: const Duration(seconds: 60), receiveTimeout: const Duration(seconds: 60)));
        final d = r.data;
        final url = d is Map ? (d['url'] ?? '').toString() : '';
        if (url.isNotEmpty) _photos.add(url);
      } catch (_) {
        _error = 'Une photo n’a pas pu être envoyée.';
      }
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _send() async {
    final it = widget.item;
    if (it == null) return;
    if (_rating == 0) {
      setState(() => _error = 'Choisissez une note de 1 à 5 étoiles.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final r = await _dio.post('/products/reviews/create/', data: {
        'order_item_id': '${it['order_item_id']}',
        'rating': _rating,
        'comment': _comment.text.trim(),
        if ('${it['variant_id'] ?? ''}'.isNotEmpty && it['variant_id'] != null) 'variant_id': '${it['variant_id']}',
        'photos': _photos,
      });
      final code = r.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Merci pour votre avis !')));
        context.pop(true);
        return;
      }
      final d = r.data;
      var msg = 'Envoi impossible. Réessayez.';
      if (code == 409) msg = 'Vous avez déjà évalué cet achat.';
      if (code == 403) msg = 'Vous ne pouvez évaluer qu’un produit reçu.';
      if (d is Map && d['error'] != null) msg = d['error'].toString();
      if (mounted) setState(() => _error = msg);
    } catch (_) {
      if (mounted) setState(() => _error = 'Pas de connexion. Réessayez.');
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Votre avis'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: it == null
          ? const Center(child: Text('Achat introuvable.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: ('${it['product_image'] ?? ''}').startsWith('http')
                          ? CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: '${it['product_image']}', fit: BoxFit.cover)
                          : Container(color: SavedColors.bg),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('${it['product_name'] ?? ''}',
                        maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ]),
                const SizedBox(height: 24),
                Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        onPressed: () => setState(() => _rating = i),
                        iconSize: 38,
                        icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: i <= _rating ? const Color(0xFFFF9500) : const Color(0xFFDBE0E6)),
                      ),
                  ]),
                ),
                Center(child: Text(_labels[_rating], style: const TextStyle(color: SavedColors.mute, fontWeight: FontWeight.w600))),
                const SizedBox(height: 16),
                TextField(
                  controller: _comment,
                  maxLines: 5,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    hintText: tr('Votre commentaire (facultatif)'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final u in _photos)
                    Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 72, height: 72, child: CachedNetworkImage(cacheManager: AppImageCache.instance, imageUrl: u, fit: BoxFit.cover)),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => _photos.remove(u)),
                          child: const CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 13, color: Colors.white)),
                        ),
                      ),
                    ]),
                  if (_photos.length < _maxPhotos)
                    InkWell(
                      onTap: _uploading ? null : _addPhotos,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(border: Border.all(color: SavedColors.line), borderRadius: BorderRadius.circular(10)),
                        child: _uploading
                            ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                            : const Icon(Icons.add_a_photo_outlined, color: SavedColors.mute),
                      ),
                    ),
                ]),
                const SizedBox(height: 6),
                Text('Photos facultatives — jusqu’à $_maxPhotos.', style: const TextStyle(color: SavedColors.faint, fontSize: 12)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: const TextStyle(color: SavedColors.danger)),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: (_sending || _uploading) ? null : _send,
                  style: FilledButton.styleFrom(backgroundColor: SavedColors.orange, minimumSize: const Size.fromHeight(50)),
                  child: _sending
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Publier mon avis'),
                ),
              ],
            ),
    );
  }
}
