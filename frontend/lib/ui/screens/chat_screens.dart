import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import 'match_screens.dart';

class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final convs = ref.watch(conversationsProvider);
    final uid = ref.read(repoProvider).uid ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: convs.when(
        loading: () => const SkeletonList(height: 72),
        error: (e, _) => ErrorState(e, onRetry: () => ref.invalidate(conversationsProvider)),
        data: (l) => l.isEmpty
            ? const EmptyState(icon: Icons.forum_outlined, title: 'No conversations',
                message: 'Chats open automatically when a swap match is proposed.')
            : ListView.separated(
                itemCount: l.length, separatorBuilder: (_, _) => const Divider(indent: 76),
                itemBuilder: (_, i) {
                  final c = l[i];
                  final unread = c.unreadFor(uid);
                  return _ConvTile(c: c, unread: unread);
                }),
      ),
    );
  }
}

class _ConvTile extends ConsumerWidget {
  final Conversation c;
  final bool unread;
  const _ConvTile({required this.c, required this.unread});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partner = ref.watch(partnerProvider(c.matchId)).value;
    final name = partner?.fullName.split(' ').first ?? 'Swap partner';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      leading: Avatar(name, size: 44),
      title: Text(name, style: context.tt.titleSmall),
      subtitle: Text(c.lastPreview ?? 'Say hello and plan your swap', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: unread ? FontWeight.w600 : FontWeight.w400, color: unread ? context.cs.onSurface : null)),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (c.lastAt != null) Text(timeAgo(c.lastAt!), style: context.tt.bodySmall),
        if (unread) ...[const SizedBox(height: 6), Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.brand, shape: BoxShape.circle))],
      ]),
      onTap: () => context.push(ChatScreen(conversationId: c.id, title: name, matchId: c.matchId)),
    );
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  final String conversationId, title;
  final String? matchId;
  const ChatScreen({super.key, required this.conversationId, required this.title, this.matchId});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  late final Stream<List<Message>> _stream = ref.read(repoProvider).messages(widget.conversationId);
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    ref.read(repoProvider).markRead(widget.conversationId).catchError((_) {});
  }

  @override
  void dispose() {
    ref.read(repoProvider).markRead(widget.conversationId).catchError((_) {});
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await guard(context, () => ref.read(repoProvider).sendMessage(widget.conversationId, t));
    if (ok) _text.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.read(repoProvider).uid;
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [Avatar(widget.title, size: 34), const SizedBox(width: 10), Text(widget.title)]),
        actions: [
          if (widget.matchId != null)
            IconButton(tooltip: 'View match', icon: const Icon(Icons.handshake_outlined),
                onPressed: () => context.push(MatchDetailScreen(matchId: widget.matchId!))),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Message>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) return ErrorState(snap.error!, onRetry: () => setState(() {}));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final msgs = snap.data!.reversed.toList();
              if (msgs.isNotEmpty) ref.read(repoProvider).markRead(widget.conversationId).catchError((_) {});
              if (msgs.isEmpty) {
                return const EmptyState(icon: Icons.waving_hand_outlined, title: 'Start the conversation',
                    message: 'Agree on timing and the UMS mutual-transfer steps. Never share passwords or pay anyone.');
              }
              return ListView.builder(
                reverse: true, padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), itemCount: msgs.length,
                itemBuilder: (_, i) {
                  final m = msgs[i];
                  final mine = m.senderId == uid;
                  final showTime = i == msgs.length - 1 || msgs[i + 1].createdAt.difference(m.createdAt).inMinutes.abs() > 10;
                  return Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
                    if (showTime) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Center(child: Text('${dateLabel(m.createdAt)} · ${clock(m.createdAt)}', style: context.tt.bodySmall))),
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: mine ? AppColors.brand : context.cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18), topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(mine ? 18 : 4), bottomRight: Radius.circular(mine ? 4 : 18)),
                      ),
                      child: Text(m.body, style: TextStyle(color: mine ? Colors.white : context.cs.onSurface, fontSize: 15, height: 1.35)),
                    ),
                  ]);
                },
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.cs.outlineVariant))),
            child: Row(children: [
              Expanded(child: TextField(
                controller: _text, minLines: 1, maxLines: 5, maxLength: 2000, textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(hintText: 'Message', counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12)))),
              const SizedBox(width: 6),
              IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.arrow_upward_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}
