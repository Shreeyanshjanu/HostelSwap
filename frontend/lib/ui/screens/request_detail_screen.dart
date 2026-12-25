import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';
import 'create_request_screen.dart';
import 'match_screens.dart';

/// Compatibility mirror of the server's compatibility() function (for UI hints only;
/// the server is the source of truth).
int localScore(SwapRequest mine, SwapRequest theirs) {
  if (mine.gender != theirs.gender || mine.ownerId == theirs.ownerId) return 0;
  if (!(mine.desiredHostels.contains(theirs.currentHostel) && theirs.desiredHostels.contains(mine.currentHostel))) return 0;
  var s = 60;
  if (mine.desiredAc != null && mine.desiredAc != theirs.currentAc) return 0;
  if (theirs.desiredAc != null && theirs.desiredAc != mine.currentAc) return 0;
  s += 20;
  s += (mine.desiredSeater == null || mine.desiredSeater == theirs.currentSeater) ? 10 : -15;
  s += (theirs.desiredSeater == null || theirs.desiredSeater == mine.currentSeater) ? 10 : -15;
  return s < 1 ? 1 : s;
}

class RequestDetailScreen extends ConsumerWidget {
  final String requestId;
  const RequestDetailScreen({super.key, required this.requestId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final req = ref.watch(requestProvider(requestId));
    final uid = ref.read(repoProvider).uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Request')),
      body: req.when(
        loading: () => const SkeletonList(count: 2, height: 180),
        error: (e, _) => ErrorState(e, onRetry: () => ref.invalidate(requestProvider(requestId))),
        data: (r) => r == null
            ? const EmptyState(icon: Icons.search_off_rounded, title: 'Request unavailable',
                message: 'It may have expired, been cancelled or already matched.')
            : (r.ownerId == uid ? _OwnerView(r: r) : _VisitorView(r: r)),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final SwapRequest r;
  const _Header(this.r);
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            StatusChip.request(r.effectiveStatus),
            const Spacer(),
            Text(expiresIn(r.expiresAt), style: context.tt.bodySmall),
          ]),
          const SizedBox(height: 20),
          SwapRoute(from: r.currentHostel, to: r.desiredHostels, fromLabel: r.currentLabel, toLabel: r.desiredLabel, large: true),
          if (r.reason != null && r.reason!.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Reason', style: context.tt.labelLarge),
            const SizedBox(height: 4),
            Text(r.reason!, style: context.tt.bodyLarge),
          ],
          const SizedBox(height: 16),
          Text('Posted ${timeAgo(r.createdAt)}', style: context.tt.bodySmall),
        ]),
      );
}

class _VisitorView extends ConsumerWidget {
  final SwapRequest r;
  const _VisitorView({required this.r});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = (ref.watch(myRequestsProvider).value ?? const <SwapRequest>[])
        .where((m) => m.effectiveStatus == ReqStatus.active).toList();
    final applied = ref.watch(appliedIdsProvider).value?.contains(r.id) ?? false;
    final compatible = mine.where((m) => localScore(m, r) > 0).toList();

    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Avatar(r.ownerFirstName ?? 'S', size: 44),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.ownerFirstName ?? 'Student', style: context.tt.titleMedium),
          VerifiedBadge(r.ownerVerification ?? 'unverified'),
        ])),
        IconButton(tooltip: 'Report', icon: const Icon(Icons.flag_outlined), onPressed: () => _report(context, ref)),
      ]),
      const SizedBox(height: 16),
      _Header(r),
      const SizedBox(height: 20),
      if (applied)
        const InfoBanner(icon: Icons.check_circle_outline_rounded, color: AppColors.teal,
            text: "You've expressed interest. The owner will review it – you'll get a notification if they accept.")
      else if (mine.isEmpty)
        const InfoBanner(icon: Icons.info_outline_rounded,
            text: 'To express interest, first post your own request that includes this hostel. A swap needs both rooms on the table.')
      else if (compatible.isEmpty)
        InfoBanner(icon: Icons.block_rounded, color: AppColors.amber,
            text: "None of your active requests is compatible. They want ${r.desiredHostels.join(', ')}"
                "${r.desiredAc == null ? '' : (r.desiredAc! ? ' (AC)' : ' (air-cooled)')} and you must want ${r.currentHostel}."),
      const SizedBox(height: 16),
      if (!applied && compatible.isNotEmpty)
        FilledButton.icon(icon: const Icon(Icons.favorite_rounded), label: const Text("I'm interested"),
            onPressed: () => _interest(context, ref, compatible)),
      const SizedBox(height: 12),
      Text('HostelSwap helps students coordinate. Any room change must still be approved by LPU Residential Services.',
          style: context.tt.bodySmall, textAlign: TextAlign.center),
    ]);
  }

  Future<void> _interest(BuildContext context, WidgetRef ref, List<SwapRequest> options) async {
    String selected = options.first.id;
    final msg = TextEditingController();
    final go = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Offer your room', style: context.tt.titleLarge),
          const SizedBox(height: 6),
          Text('Choose which of your requests to offer in exchange.', style: context.tt.bodyMedium),
          const SizedBox(height: 14),
          RadioGroup<String>(
            groupValue: selected, onChanged: (v) => set(() => selected = v!),
            child: Column(children: [
              for (final o in options)
                RadioListTile<String>(value: o.id, contentPadding: EdgeInsets.zero,
                    title: Text('${o.currentHostel} · ${o.currentLabel}'),
                    subtitle: Text('${localScore(o, r)}% compatible')),
            ]),
          ),
          TextField(controller: msg, maxLength: 300, maxLines: 2,
              decoration: const InputDecoration(hintText: 'Add a short note (optional)')),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send interest')),
        ]),
      )),
    );
    if (go != true || !context.mounted) return;
    final ok = await guard(context, () => ref.read(repoProvider).expressInterest(r.id, selected, msg.text.trim().isEmpty ? null : msg.text.trim()),
        success: 'Interest sent');
    if (ok) refreshSwaps(ref);
  }

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Report this request'),
      content: TextField(controller: c, maxLines: 3, decoration: const InputDecoration(hintText: 'What is wrong? (fake, abusive, spam…)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(d, true), child: const Text('Report')),
      ],
    ));
    if (ok == true && context.mounted && c.text.trim().length >= 5) {
      await guard(context, () => ref.read(repoProvider).report(userId: r.ownerId, requestId: r.id, reason: c.text.trim()),
          success: 'Thanks – our team will review it');
    }
  }
}

class _OwnerView extends ConsumerWidget {
  final SwapRequest r;
  const _OwnerView({required this.r});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interests = (ref.watch(incomingProvider).value ?? const <Interest>[]).where((i) => i.requestId == r.id).toList();
    final candidates = r.effectiveStatus == ReqStatus.active ? ref.watch(candidatesProvider(r.id)) : null;
    final matches = (ref.watch(matchesProvider).value ?? const <Match>[])
        .where((m) => (m.requestAId == r.id || m.requestBId == r.id) && m.status != 'cancelled').toList();

    return RefreshIndicator(
      onRefresh: () async {
        refreshSwaps(ref);
        ref.invalidate(requestProvider(r.id));
        ref.invalidate(candidatesProvider(r.id));
      },
      child: ListView(padding: const EdgeInsets.all(20), children: [
        _Header(r),
        if (r.currentRoom != null) Padding(padding: const EdgeInsets.only(top: 10),
            child: Text('Your room: ${r.currentRoom} (private)', style: context.tt.bodySmall)),
        const SizedBox(height: 16),
        if (r.effectiveStatus == ReqStatus.active)
          Row(children: [
            Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit'),
                onPressed: () => context.push(CreateRequestScreen(editing: r)))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(
              icon: const Icon(Icons.close_rounded, size: 18), label: const Text('Cancel'),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
              onPressed: () async {
                if (!await confirmDialog(context, title: 'Cancel this request?',
                    message: 'It will be removed from Browse and pending interests will be closed.', confirm: 'Cancel request', destructive: true)) return;
                if (!context.mounted) return;
                final ok = await guard(context, () => ref.read(repoProvider).cancelRequest(r.id), success: 'Request cancelled');
                if (ok) { refreshSwaps(ref); ref.invalidate(requestProvider(r.id)); }
              })),
          ])
        else if ([ReqStatus.cancelled, ReqStatus.expired, ReqStatus.completed].contains(r.effectiveStatus))
          OutlinedButton.icon(icon: const Icon(Icons.delete_outline_rounded), label: const Text('Delete permanently'),
              onPressed: () async {
                if (!await confirmDialog(context, title: 'Delete request?', message: 'This cannot be undone.', confirm: 'Delete', destructive: true)) return;
                if (!context.mounted) return;
                final ok = await guard(context, () => ref.read(repoProvider).deleteRequest(r.id), success: 'Deleted');
                if (ok && context.mounted) { refreshSwaps(ref); Navigator.pop(context); }
              }),
        for (final m in matches) ...[
          const SizedBox(height: 16),
          Panel(onTap: () => context.push(MatchDetailScreen(matchId: m.id)), child: Row(children: [
            const Icon(Icons.handshake_rounded, color: AppColors.teal),
            const SizedBox(width: 12),
            Expanded(child: Text('Match · ${m.compatibility}% compatible', style: context.tt.titleSmall)),
            StatusChip.match(m.status),
          ])),
        ],
        SectionHeaderInline('Interested students (${interests.where((i) => i.status == 'pending').length})'),
        if (interests.isEmpty)
          Text('No one yet. Compatible students will appear below – they can send interest from Browse.', style: context.tt.bodyMedium)
        else
          for (final i in interests) Padding(padding: const EdgeInsets.only(bottom: 10), child: InterestTile(i: i, incoming: true)),
        if (candidates != null) ...[
          const SectionHeaderInline('Compatible requests right now'),
          candidates.when(
            loading: () => const Skeleton(height: 90),
            error: (e, _) => Text(friendlyError(e)),
            data: (l) => l.isEmpty
                ? Text('No mutual matches yet. We match students whose current hostel is in each other\'s wish list.', style: context.tt.bodyMedium)
                : Column(children: [
                    for (final c in l) Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Panel(
                        onTap: () => context.push(RequestDetailScreen(requestId: c.requestId)),
                        child: Row(children: [
                          _ScoreRing(c.score),
                          const SizedBox(width: 14),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [HostelTag(c.currentHostel), const SizedBox(width: 8),
                              Text('${c.currentAc ? 'AC' : 'Air-cooled'} · ${c.currentSeater}-seater', style: context.tt.bodySmall)]),
                            const SizedBox(height: 6),
                            Text('${c.ownerFirstName} · wants ${c.desiredHostels.join(', ')}', style: context.tt.bodySmall),
                          ])),
                          const Icon(Icons.chevron_right_rounded),
                        ]),
                      ),
                    ),
                  ]),
          ),
        ],
      ]),
    );
  }
}


class SectionHeaderInline extends StatelessWidget {
  final String text;
  const SectionHeaderInline(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 28, bottom: 12), child: Text(text, style: context.tt.titleMedium));
}

class _ScoreRing extends StatelessWidget {
  final int score;
  const _ScoreRing(this.score);
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 48, height: 48,
        child: Stack(alignment: Alignment.center, children: [
          CircularProgressIndicator(value: score / 100, strokeWidth: 4, backgroundColor: context.cs.outlineVariant,
              color: score >= 80 ? AppColors.teal : AppColors.amber),
          Text('$score', style: context.tt.labelLarge),
        ]),
      );
}

/// Interest row used in request details and the swaps screen.
class InterestTile extends ConsumerWidget {
  final Interest i;
  final bool incoming;
  const InterestTile({super.key, required this.i, required this.incoming});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = incoming ? i.offer : i.request;
    final mine = incoming ? i.request : i.offer;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(incoming ? 'Offer from a ${other?.currentHostel ?? ''} resident' : 'Your interest in ${other?.currentHostel ?? ''}',
              style: context.tt.titleSmall)),
          StatusChip.interest(i.status),
        ]),
        const SizedBox(height: 12),
        if (other != null && mine != null)
          SwapRoute(from: mine.currentHostel, to: [other.currentHostel], fromLabel: 'You · ${mine.currentLabel}',
              toLabel: 'Them · ${other.currentLabel}'),
        if (i.message != null) ...[
          const SizedBox(height: 10),
          Text('“${i.message}”', style: context.tt.bodyMedium),
        ],
        const SizedBox(height: 6),
        Text(timeAgo(i.createdAt), style: context.tt.bodySmall),
        if (i.status == 'pending') ...[
          const SizedBox(height: 12),
          if (incoming)
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _respond(context, ref, false), child: const Text('Decline'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => _respond(context, ref, true), child: const Text('Accept'))),
            ])
          else
            OutlinedButton(onPressed: () async {
              if (!await confirmDialog(context, title: 'Withdraw interest?', message: 'The owner will no longer see your offer.', confirm: 'Withdraw')) return;
              if (!context.mounted) return;
              final ok = await guard(context, () => ref.read(repoProvider).withdrawInterest(i.id), success: 'Interest withdrawn');
              if (ok) refreshSwaps(ref);
            }, child: const Text('Withdraw')),
        ],
      ]),
    );
  }

  Future<void> _respond(BuildContext context, WidgetRef ref, bool accept) async {
    if (accept && !await confirmDialog(context, title: 'Accept this offer?',
        message: 'This proposes a match. You both still need to confirm before contact details are shared. '
            'Both requests are paused while the match is pending.', confirm: 'Accept')) {
      return;
    }
    if (!context.mounted) return;
    String? matchId;
    final ok = await guard(context, () async => matchId = await ref.read(repoProvider).respondInterest(i.id, accept),
        success: accept ? 'Match proposed – waiting for their confirmation' : 'Declined');
    if (!ok) return;
    refreshSwaps(ref);
    if (accept && matchId != null && context.mounted) context.push(MatchDetailScreen(matchId: matchId!));
  }
}
