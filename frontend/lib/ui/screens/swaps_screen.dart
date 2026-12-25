import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';
import 'create_request_screen.dart';
import 'match_screens.dart';
import 'request_detail_screen.dart';

class SwapsScreen extends ConsumerWidget {
  const SwapsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inPending = ref.watch(incomingProvider).value?.where((i) => i.status == 'pending').length ?? 0;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My swaps'),
          actions: [
            TextButton.icon(onPressed: () => context.push(const MatchesScreen()),
                icon: const Icon(Icons.handshake_outlined, size: 18), label: const Text('Matches')),
            const SizedBox(width: 8),
          ],
          bottom: TabBar(
            dividerColor: context.cs.outlineVariant, indicatorSize: TabBarIndicatorSize.label,
            labelStyle: context.tt.labelLarge, tabAlignment: TabAlignment.fill,
            tabs: [
              const Tab(text: 'Requests'),
              Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('Incoming'),
                if (inPending > 0) ...[const SizedBox(width: 6), Badge(label: Text('$inPending'))],
              ])),
              const Tab(text: 'Sent'),
            ],
          ),
        ),
        body: const TabBarView(children: [_MyRequests(), _Interests(incoming: true), _Interests(incoming: false)]),
      ),
    );
  }
}

class _MyRequests extends ConsumerWidget {
  const _MyRequests();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myRequestsProvider);
    return RefreshIndicator(
      onRefresh: () async { refreshSwaps(ref); await ref.read(myRequestsProvider.future); },
      child: mine.when(
        loading: () => const SkeletonList(),
        error: (e, _) => ListView(children: [ErrorState(e, onRetry: () => ref.invalidate(myRequestsProvider))]),
        data: (list) {
          if (list.isEmpty) {
            return ListView(children: [
              const SizedBox(height: 60),
              EmptyState(icon: Icons.post_add_rounded, title: 'No requests yet',
                  message: 'Post what you have and where you want to move. You can have up to 5 active requests.',
                  action: 'Post a request', onAction: () => context.push(const CreateRequestScreen())),
            ]);
          }
          final live = list.where((r) => [ReqStatus.active, ReqStatus.matched, ReqStatus.confirmed].contains(r.effectiveStatus)).toList();
          final past = list.where((r) => !live.contains(r)).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            Row(children: [
              Expanded(child: Text('${live.where((r) => r.effectiveStatus == ReqStatus.active || r.status == ReqStatus.matched).length} of 5 active',
                  style: context.tt.bodyMedium)),
              TextButton.icon(onPressed: () => context.push(const CreateRequestScreen()),
                  icon: const Icon(Icons.add_rounded), label: const Text('New')),
            ]),
            const SizedBox(height: 4),
            for (final r in live) Padding(padding: const EdgeInsets.only(bottom: 12),
                child: RequestCard(r: r, showOwner: false, mine: true, onTap: () => context.push(RequestDetailScreen(requestId: r.id)))),
            if (past.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 10), child: Text('History', style: context.tt.titleSmall)),
              for (final r in past) Padding(padding: const EdgeInsets.only(bottom: 12),
                  child: Opacity(opacity: 0.75, child: RequestCard(r: r, showOwner: false, mine: true,
                      onTap: () => context.push(RequestDetailScreen(requestId: r.id))))),
            ],
          ]);
        },
      ),
    );
  }
}

class _Interests extends ConsumerWidget {
  final bool incoming;
  const _Interests({required this.incoming});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = incoming ? incomingProvider : outgoingProvider;
    final data = ref.watch(p);
    return RefreshIndicator(
      onRefresh: () async { ref.invalidate(p); await ref.read(p.future); },
      child: data.when(
        loading: () => const SkeletonList(),
        error: (e, _) => ListView(children: [ErrorState(e, onRetry: () => ref.invalidate(p))]),
        data: (list) => list.isEmpty
            ? ListView(children: [
                const SizedBox(height: 60),
                EmptyState(
                  icon: incoming ? Icons.move_to_inbox_outlined : Icons.outbox_outlined,
                  title: incoming ? 'No offers yet' : 'No interests sent',
                  message: incoming ? 'When a compatible student offers their room for yours, it shows up here.'
                      : 'Find a request on Browse and offer one of your rooms.'),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16), itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => InterestTile(i: list[i], incoming: incoming)),
      ),
    );
  }
}
