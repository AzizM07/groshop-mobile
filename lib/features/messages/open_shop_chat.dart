import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/api/messaging_api.dart';
import 'chat_screen.dart' show ChatHint;

/// Ouvre LA discussion avec une boutique (la crée si c'est la première fois).
Future<void> openShopChat(BuildContext context, WidgetRef ref, String? slug, {String? name}) async {
  if (slug == null || slug.isEmpty) {
    context.go('/dashboard/messages');
    return;
  }
  final api = ref.read(messagingApiProvider);
  try {
    final id = (await api.resolve(slug)).id ?? await api.start(slug);
    if (context.mounted) context.push('/messages/$id', extra: ChatHint(name: name ?? '', slug: slug));
  } catch (_) {
    if (context.mounted) context.go('/dashboard/messages');
  }
}
