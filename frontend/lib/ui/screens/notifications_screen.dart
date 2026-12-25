import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import 'chat_screens.dart';
import 'match_screens.dart';
import 'request_detail_screen.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  (IconData, Color) _style(String kind) => switch (kind) {
        'interest' => (Icons.favorite_rounded, AppColors.brand),
        'match' => (Icons.handshake_rounded, AppColors.teal),
        'confirmation' => (Icons.verified_rounded, AppColors.teal),
        'expiry' => (Icons.timer_outlined, AppColors.amber),
        'message' => (Icons.chat_bubble_rounded, const Color(0xFF3B6FD8)),
        _ => (Icons.notifications_rounded, AppColors.ink3),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: [
        if (unread > 0) TextButton(onPressed: () => ref.read(repoProvider).markAllNotificationsRead(), child: const Text('Mark all read')),
        const SizedBox(width: 8),
      ]),
      body: list.when(
        loading: () => const SkeletonList(height: 70),
        error: (e, _) => ErrorState(e, onRetry: () => ref.invalidate(notificationsProvider)),
        data: (l) => l.isEmpty
            ? const EmptyState(icon: Icons.notifications_none_rounded, title: "You're all caught up",
                message: 'Interest, matches, confirmations and expiry reminders will appear here.')
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8), itemCount: l.length,
                separatorBuilder: (_, _) => const Divider(indent: 72),
                itemBuilder: (_, i) {
                  final n = l[i];
                  final (icon, color) = _style(n.kind);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    tileColor: n.unread ? context.cs.primaryContainer.withValues(alpha: 0.25) : null,
                    leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                        child: Icon(icon, color: color, size: 20)),
                    title: Text(n.title, style: context.tt.titleSmall),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const SizedBox(height: 2),
                      Text(n.body, style: context.tt.bodyMedium),
                      const SizedBox(height: 4),
                      Text(timeAgo(n.createdAt), style: context.tt.bodySmall),
                    ]),
                    onTap: () => _open(context, ref, n),
                  );
                }),
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref, AppNotification n) {
    if (n.unread) ref.read(repoProvider).markNotificationRead(n.id).catchError((_) {});
    refreshSwaps(ref);
    final d = n.data;
    if (d['conversation_id'] != null && n.kind == 'message') {
      context.push(ChatScreen(conversationId: d['conversation_id'], title: 'Chat'));
    } else if (d['match_id'] != null) {
      context.push(MatchDetailScreen(matchId: d['match_id']));
    } else if (d['request_id'] != null) {
      context.push(RequestDetailScreen(requestId: d['request_id']));
    }
  }
}
