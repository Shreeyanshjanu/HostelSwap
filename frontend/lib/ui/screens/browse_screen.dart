import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';
import 'create_request_screen.dart';
import 'request_detail_screen.dart';

class BrowseScreen extends ConsumerWidget {
  const BrowseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(feedFilterProvider);
    final feed = ref.watch(feedProvider);
    final applied = ref.watch(appliedIdsProvider).value ?? const <String>{};
    final me = ref.watch(profileProvider).value;
    final hostels = (ref.watch(hostelsProvider).value ?? const <Hostel>[]).where((h) => me == null || h.gender == me.gender).toList();
    final notifier = ref.read(feedFilterProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Browse swaps'),
        actions: [
          IconButton(
            tooltip: 'Filters',
            onPressed: () => _openFilters(context, ref, hostels),
            icon: Badge(isLabelVisible: f.activeCount > 0, label: Text('${f.activeCount}'), child: const Icon(Icons.tune_rounded))),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(const CreateRequestScreen()),
        icon: const Icon(Icons.add_rounded), label: const Text('Post')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), children: [
            FilterChip(
              avatar: const Icon(Icons.bolt_rounded, size: 16), label: const Text('Fits my hostel'),
              selected: f.compatibleOnly, onSelected: (v) => notifier.set(f.copyWith(compatibleOnly: v))),
            const SizedBox(width: 8),
            for (final h in hostels) ...[
              ChoiceChip(label: Text(h.code), selected: f.hostel == h.code,
                  onSelected: (v) => notifier.set(f.copyWith(hostel: v ? h.code : null))),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(feedProvider);
              ref.invalidate(appliedIdsProvider);
              await ref.read(feedProvider.future);
            },
            child: feed.when(
              loading: () => const SkeletonList(),
              error: (e, _) => ListView(children: [ErrorState(e, onRetry: () => ref.invalidate(feedProvider))]),
              data: (list) => list.isEmpty
                  ? ListView(children: [
                      const SizedBox(height: 60),
                      EmptyState(
                        icon: Icons.inbox_outlined, title: 'No matching requests',
                        message: f.activeCount > 0 ? 'Try removing some filters.' : 'Be the first – post your swap request.',
                        action: f.activeCount > 0 ? 'Clear filters' : 'Post a request',
                        onAction: () => f.activeCount > 0 ? notifier.set(const FeedFilter()) : context.push(const CreateRequestScreen())),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1), duration: Duration(milliseconds: 260 + (i.clamp(0, 6) * 40)),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c)),
                        child: RequestCard(
                          r: list[i], applied: applied.contains(list[i].id),
                          compatible: me != null && list[i].desiredHostels.contains(me.hostel),
                          onTap: () => context.push(RequestDetailScreen(requestId: list[i].id))),
                      ),
                    ),
            ),
          ),
        ),
      ]),
    );
  }

  void _openFilters(BuildContext context, WidgetRef ref, List<Hostel> hostels) {
    var f = ref.read(feedFilterProvider);
    showModalBottomSheet(
      context: context, isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Filters', style: context.tt.titleLarge),
            const SizedBox(height: 18),
            Text('They want to move to', style: context.tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final h in hostels)
                ChoiceChip(label: Text(h.code), selected: f.desired == h.code,
                    onSelected: (v) => set(() => f = f.copyWith(desired: v ? h.code : null))),
            ]),
            const SizedBox(height: 18),
            Text('Room type they have', style: context.tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('AC'), selected: f.ac == true, onSelected: (v) => set(() => f = f.copyWith(ac: v ? true : null))),
              ChoiceChip(label: const Text('Air-cooled'), selected: f.ac == false, onSelected: (v) => set(() => f = f.copyWith(ac: v ? false : null))),
            ]),
            const SizedBox(height: 18),
            Text('Seater', style: context.tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final s in [1, 2, 3, 4, 5, 6])
                ChoiceChip(label: Text('$s'), selected: f.seater == s, onSelected: (v) => set(() => f = f.copyWith(seater: v ? s : null))),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => set(() => f = const FeedFilter()), child: const Text('Reset'))),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(onPressed: () {
                ref.read(feedFilterProvider.notifier).set(f);
                Navigator.pop(c);
              }, child: const Text('Apply'))),
            ]),
          ]),
        ),
      )),
    );
  }
}
