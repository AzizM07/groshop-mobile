import 'package:flutter/material.dart' hide Text;
import 'package:groshop/widgets/page_kit.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../data/api/api_client.dart';
import '../../state/notif_inbox_provider.dart';

/// Boîte de réception : liste des notifications. À l'ouverture, tout est
/// marqué comme lu (le badge de la cloche disparaît au retour).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      ref.invalidate(notifInboxProvider);
      try {
        await ref.read(notifInboxProvider.future);
        if (!mounted) return;
        if (ref.read(notifUnreadProvider) > 0) {
          await ref.read(dioProvider).post('/notifications/inbox/read/', data: {'all': true});
        }
      } catch (_) {}
    });
  }

  String _ago(DateTime? d) {
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'À l’instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(notifInboxProvider);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const PageAppBar('Notifications', fallback: '/'),
      body: inbox.when(
        loading: () => const Center(child: CircularProgressIndicator(color: Color(0xFFFF7A2B))),
        error: (_, __) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Impossible de charger vos notifications.', style: AppTheme.body(size: 14, color: const Color(0xFF6B7280))),
            const SizedBox(height: 12),
            PillButton('Réessayer', onTap: () => ref.invalidate(notifInboxProvider)),
          ]),
        ),
        data: (box) {
          if (box.items.isEmpty) {
            return Center(
              child: Text('Aucune notification pour le moment.',
                  style: AppTheme.body(size: 14, color: const Color(0xFF6B7280))),
            );
          }
          return RefreshIndicator(
            color: const Color(0xFFFF7A2B),
            onRefresh: () async {
              ref.invalidate(notifInboxProvider);
              await ref.read(notifInboxProvider.future);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: box.items.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF0F1F3)),
              itemBuilder: (_, i) {
                final n = box.items[i];
                return InkWell(
                  onTap: n.link.startsWith('/') ? () => context.push(n.link) : null,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsetsDirectional.only(top: 6, end: 10),
                          decoration: BoxDecoration(
                            color: n.read ? Colors.transparent : const Color(0xFFFF7A2B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.raw(n.title,
                                  style: AppTheme.body(
                                      size: 14.5,
                                      weight: n.read ? FontWeight.w500 : FontWeight.w700,
                                      color: const Color(0xFF0F1419))),
                              if (n.body.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text.raw(n.body,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.body(size: 13, color: const Color(0xFF4B5563))),
                              ],
                              const SizedBox(height: 4),
                              Text(_ago(n.createdAt),
                                  style: AppTheme.body(size: 11.5, color: const Color(0xFF9CA3AF))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
