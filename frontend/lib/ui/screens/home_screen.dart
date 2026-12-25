import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';
import 'chat_screens.dart';
import 'create_request_screen.dart';
import 'match_screens.dart';
import 'notifications_screen.dart';
import 'profile_screens.dart';
import 'request_detail_screen.dart';

class HomeScreen extends ConsumerWidget {
  final void Function(int) onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final uid = ref.read(repoProvider).uid ?? '';
    final mine = ref.watch(myRequestsProvider);
    final matches = ref.watch(matchesProvider).value ?? const <Match>[];
    final incoming = ref.watch(incomingProvider).value ?? const <Interest>[];
    final feed = ref.watch(feedProvider);
    final unreadN = ref.watch(unreadNotificationsProvider);
    final unreadC = ref.watch(unreadChatsProvider);

    final activeCount = mine.value?.where((r) => r.effectiveStatus == ReqStatus.active || r.status == ReqStatus.matched).length ?? 0;
    final pendingIn = incoming.where((i) => i.status == 'pending').length;
    final needsMe = matches.where((m) => m.status == 'awaiting_confirmation' && !m.confirmedBy(uid)).toList();
    final fits = (feed.value ?? const <SwapRequest>[]).where((r) => profile != null && r.desiredHostels.contains(profile.hostel)).take(3).toList();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          refreshSwaps(ref);
          ref.invalidate(profileProvider);
          await ref.read(myRequestsProvider.future);
        },
        child: CustomScrollView(slivers: [
          SliverAppBar(
            pinned: true, toolbarHeight: 68,
            title: Row(children: [
              GestureDetector(onTap: () => context.push(const ProfileScreen()), child: Avatar(profile?.fullName ?? 'S', size: 40)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_greeting(), style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
                Text(profile?.firstName ?? '', style: context.tt.titleLarge, overflow: TextOverflow.ellipsis),
              ])),
            ]),
            actions: [
              IconButton(tooltip: 'Messages', onPressed: () => context.push(const ConversationsScreen()),
                  icon: Badge(isLabelVisible: unreadC > 0, label: Text('$unreadC'), child: const Icon(Icons.chat_bubble_outline_rounded))),
              IconButton(tooltip: 'Notifications', onPressed: () => context.push(const NotificationsScreen()),
                  icon: Badge(isLabelVisible: unreadN > 0, label: Text('$unreadN'), child: const Icon(Icons.notifications_none_rounded))),
              const SizedBox(width: 8),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverList.list(children: [
              _HeroCard(hostel: profile?.hostel ?? '–', verified: profile?.verification ?? 'unverified',
                  onPost: () => context.push(const CreateRequestScreen())),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Stat(label: 'Active requests', value: '$activeCount/5', icon: Icons.layers_outlined, onTap: () => onNavigate(2))),
                const SizedBox(width: 10),
                Expanded(child: _Stat(label: 'Interested in you', value: '$pendingIn', icon: Icons.favorite_border_rounded, onTap: () => onNavigate(2),
                    highlight: pendingIn > 0)),
                const SizedBox(width: 10),
                Expanded(child: _Stat(label: 'Matches', value: '${matches.where((m) => m.status != 'cancelled').length}',
                    icon: Icons.handshake_outlined, onTap: () => context.push(const MatchesScreen()))),
              ]),
            ]),
          ),
          if (needsMe.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionHeader('Needs your confirmation')),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: needsMe.length, separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => Panel(
                  color: AppColors.amber.withValues(alpha: 0.08),
                  onTap: () => context.push(MatchDetailScreen(matchId: needsMe[i].id)),
                  child: Row(children: [
                    const Icon(Icons.hourglass_top_rounded, color: AppColors.amber),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('A swap is waiting for you', style: context.tt.titleSmall),
                      Text('${needsMe[i].compatibility}% compatible · confirm or cancel', style: context.tt.bodySmall),
                    ])),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(child: SectionHeader('Requests that fit you', action: 'See all', onAction: () => onNavigate(1))),
          if (feed.isLoading && !feed.hasValue)
            const SliverToBoxAdapter(child: SkeletonList(count: 2))
          else if (fits.isEmpty)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Panel(child: Row(children: [
                Icon(Icons.search_rounded, color: context.cs.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(child: Text('No one is asking for ${profile?.hostel ?? 'your hostel'} right now. Post a request so they can find you.',
                    style: context.tt.bodyMedium)),
              ])),
            ))
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: fits.length, separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => RequestCard(r: fits[i], compatible: true,
                    onTap: () => context.push(RequestDetailScreen(requestId: fits[i].id))),
              ),
            ),
          const SliverToBoxAdapter(child: SectionHeader('Before you swap')),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            sliver: SliverToBoxAdapter(
              child: Panel(
                onTap: () => onNavigate(3),
                child: Row(children: [
                  Container(width: 44, height: 44, decoration: BoxDecoration(color: context.cs.secondaryContainer, borderRadius: BorderRadius.circular(14)),
                      child: Icon(Icons.auto_awesome_rounded, color: context.cs.onSecondaryContainer)),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ask the hostel assistant', style: context.tt.titleSmall),
                    Text('Room-change fees, mutual transfer, refunds – answered from LPU documents.', style: context.tt.bodySmall),
                  ])),
                  const Icon(Icons.chevron_right_rounded),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }
}

class _HeroCard extends StatelessWidget {
  final String hostel, verified;
  final VoidCallback onPost;
  const _HeroCard({required this.hostel, required this.verified, required this.onPost});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(Radii.l),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF1B1F2A), Color(0xFF12141B)]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Your hostel', style: context.tt.bodySmall?.copyWith(color: Colors.white60)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(999)),
              child: Text(verified == 'verified' ? 'Verified student' : 'Unverified account',
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 6),
          Text(hostel, style: context.tt.displaySmall?.copyWith(color: Colors.white)),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Want to move? Post where you want to be.', style: context.tt.bodyMedium?.copyWith(color: Colors.white70))),
            const SizedBox(width: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 16)),
              onPressed: onPost, icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Post swap')),
          ]),
        ]),
      );
}

class _Stat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;
  const _Stat({required this.label, required this.value, required this.icon, required this.onTap, this.highlight = false});
  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap, padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: highlight ? AppColors.brand : context.cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(value, style: context.tt.titleLarge),
          const SizedBox(height: 2),
          Text(label, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}
