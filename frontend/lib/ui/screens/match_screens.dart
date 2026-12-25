import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';
import 'chat_screens.dart';

final matchProvider = FutureProvider.family<Match?, String>((ref, id) => ref.read(repoProvider).matchById(id));
final partnerProvider = FutureProvider.family<Partner?, String>((ref, id) => ref.read(repoProvider).partner(id));

class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(matchesProvider);
    final uid = ref.read(repoProvider).uid ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Matches')),
      body: RefreshIndicator(
        onRefresh: () async { ref.invalidate(matchesProvider); await ref.read(matchesProvider.future); },
        child: matches.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ListView(children: [ErrorState(e, onRetry: () => ref.invalidate(matchesProvider))]),
          data: (l) => l.isEmpty
              ? ListView(children: const [SizedBox(height: 60), EmptyState(icon: Icons.handshake_outlined, title: 'No matches yet',
                  message: 'A match is created when a request owner accepts a compatible offer. Both of you then confirm.')])
              : ListView.separated(
                  padding: const EdgeInsets.all(16), itemCount: l.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final m = l[i];
                    final waitingMe = m.status == 'awaiting_confirmation' && !m.confirmedBy(uid);
                    return Panel(
                      onTap: () => context.push(MatchDetailScreen(matchId: m.id)),
                      child: Row(children: [
                        Container(width: 44, height: 44, decoration: BoxDecoration(
                            color: (waitingMe ? AppColors.amber : AppColors.teal).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                            child: Icon(waitingMe ? Icons.hourglass_top_rounded : Icons.handshake_rounded, color: waitingMe ? AppColors.amber : AppColors.teal)),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(waitingMe ? 'Your confirmation needed' : '${m.compatibility}% compatible swap', style: context.tt.titleSmall),
                          const SizedBox(height: 4),
                          Text('Proposed ${timeAgo(m.createdAt)}', style: context.tt.bodySmall),
                        ])),
                        StatusChip.match(m.status),
                      ]),
                    );
                  }),
        ),
      ),
    );
  }
}

class MatchDetailScreen extends ConsumerWidget {
  final String matchId;
  const MatchDetailScreen({super.key, required this.matchId});

  void _refresh(WidgetRef ref) {
    ref.invalidate(matchProvider(matchId));
    ref.invalidate(partnerProvider(matchId));
    refreshSwaps(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = ref.watch(matchProvider(matchId));
    final uid = ref.read(repoProvider).uid ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Swap match')),
      body: match.when(
        loading: () => const SkeletonList(count: 2, height: 160),
        error: (e, _) => ErrorState(e, onRetry: () => _refresh(ref)),
        data: (m) {
          if (m == null) return const EmptyState(icon: Icons.search_off_rounded, title: 'Match not found', message: 'It may have been removed.');
          final mineReq = ref.watch(requestProvider(m.myRequest(uid))).value;
          final theirReq = ref.watch(requestProvider(m.partnerRequest(uid))).value;
          final partner = ref.watch(partnerProvider(m.id)).value;
          final iConfirmed = m.confirmedBy(uid), theyConfirmed = m.partnerConfirmed(uid);
          final open = m.status == 'awaiting_confirmation';
          return RefreshIndicator(
            onRefresh: () async => _refresh(ref),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Panel(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [StatusChip.match(m.status), const Spacer(), Text('${m.compatibility}% compatible', style: context.tt.labelLarge)]),
                  const SizedBox(height: 20),
                  if (mineReq != null && theirReq != null)
                    SwapRoute(from: mineReq.currentHostel, to: [theirReq.currentHostel], large: true,
                        fromLabel: 'You · ${mineReq.currentLabel}', toLabel: '${partner?.fullName.split(' ').first ?? 'Partner'} · ${theirReq.currentLabel}')
                  else
                    const Skeleton(height: 80),
                ]),
              ),
              const SizedBox(height: 16),
              _Steps(iConfirmed: iConfirmed, theyConfirmed: theyConfirmed, status: m.status),
              const SizedBox(height: 16),
              if (partner != null) _PartnerCard(p: partner, confirmed: m.status == 'confirmed' || m.status == 'completed'),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_bubble_outline_rounded), label: const Text('Message'),
                onPressed: m.status == 'cancelled' ? null : () async {
                  final c = await ref.read(repoProvider).conversationForMatch(m.id);
                  if (c != null && context.mounted) context.push(ChatScreen(conversationId: c.id, title: partner?.fullName.split(' ').first ?? 'Chat'));
                }),
              const SizedBox(height: 12),
              if (open && !iConfirmed)
                AsyncButton(label: 'Confirm swap', icon: Icons.verified_rounded, onPressed: () async {
                  if (!await confirmDialog(context, title: 'Confirm this swap?',
                      message: 'You are agreeing to coordinate this swap with your partner. You will still need to apply for a mutual transfer through UMS / Residential Services.',
                      confirm: 'Confirm')) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => ref.read(repoProvider).confirmMatch(m.id), success: 'Confirmed')) _refresh(ref);
                }),
              if (m.status == 'confirmed')
                AsyncButton(label: 'Mark as completed', icon: Icons.task_alt_rounded, onPressed: () async {
                  if (!await confirmDialog(context, title: 'Mark swap completed?',
                      message: 'Only do this after Residential Services has approved the transfer.', confirm: 'Mark completed')) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (await guard(context, () => ref.read(repoProvider).completeMatch(m.id), success: 'Marked completed')) _refresh(ref);
                }),
              if (open || m.status == 'confirmed') ...[
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                  onPressed: () async {
                    if (!await confirmDialog(context, title: 'Cancel match?',
                        message: 'Both requests return to Browse (if not expired). Your partner will be notified.', confirm: 'Cancel match', destructive: true)) {
                      return;
                    }
                    if (!context.mounted) return;
                    if (await guard(context, () => ref.read(repoProvider).cancelMatch(m.id), success: 'Match cancelled')) _refresh(ref);
                  },
                  child: const Text('Cancel match')),
              ],
              const SizedBox(height: 12),
              const InfoBanner(icon: Icons.gavel_rounded,
                  text: 'HostelSwap only helps you coordinate. Official room changes are processed by LPU Residential Services '
                      '(UMS → Residential Services → Hostel Booking) and may involve a processing fee.'),
            ]),
          );
        },
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  final bool iConfirmed, theyConfirmed;
  final String status;
  const _Steps({required this.iConfirmed, required this.theyConfirmed, required this.status});
  @override
  Widget build(BuildContext context) {
    final steps = [
      ('Offer accepted', true),
      ('You confirmed', iConfirmed),
      ('Partner confirmed', theyConfirmed),
      ('Apply via UMS & complete', status == 'completed'),
    ];
    return Panel(
      child: Column(children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300), width: 26, height: 26,
                decoration: BoxDecoration(shape: BoxShape.circle,
                    color: steps[i].$2 ? AppColors.teal : Colors.transparent,
                    border: Border.all(color: steps[i].$2 ? AppColors.teal : context.cs.outline, width: 1.5)),
                child: steps[i].$2 ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                    : Center(child: Text('${i + 1}', style: context.tt.labelSmall)),
              ),
              const SizedBox(width: 12),
              Text(steps[i].$1, style: context.tt.bodyLarge?.copyWith(
                  color: steps[i].$2 ? context.cs.onSurface : context.cs.onSurfaceVariant,
                  fontWeight: steps[i].$2 ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        if (status == 'cancelled') Padding(padding: const EdgeInsets.only(top: 8),
            child: Text('This match was cancelled.', style: TextStyle(color: context.cs.error))),
      ]),
    );
  }
}

class _PartnerCard extends StatelessWidget {
  final Partner p;
  final bool confirmed;
  const _PartnerCard({required this.p, required this.confirmed});
  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(p.fullName, size: 44),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(confirmed ? p.fullName : p.fullName.split(' ').first, style: context.tt.titleMedium),
              Row(children: [Text('${p.hostel} · ', style: context.tt.bodySmall), VerifiedBadge(p.verification)]),
            ])),
          ]),
          const SizedBox(height: 14),
          if (confirmed && p.phone != null) ...[
            Row(children: [
              Icon(Icons.phone_rounded, size: 18, color: context.cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(child: SelectableText(p.phone!, style: context.tt.titleSmall)),
              IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded, size: 18), onPressed: () {
                Clipboard.setData(ClipboardData(text: p.phone!));
                context.toast('Number copied');
              }),
              IconButton(tooltip: 'Call', icon: const Icon(Icons.call_outlined, size: 18),
                  onPressed: () => launchUrl(Uri.parse('tel:${p.phone}'))),
            ]),
            if (p.room != null) Text('Room ${p.room}', style: context.tt.bodySmall),
          ] else
            Row(children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: context.cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(child: Text('Phone number and room are shared after both of you confirm.', style: context.tt.bodySmall)),
            ]),
        ]),
      );
}
