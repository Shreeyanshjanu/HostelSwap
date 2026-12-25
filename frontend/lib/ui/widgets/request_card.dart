import 'package:flutter/material.dart';

import '../../core/validators.dart';
import '../../data/models.dart';
import 'common.dart';

/// "BH-2  ⇄  BH-1 / BH-4" visual used on cards and details.
class SwapRoute extends StatelessWidget {
  final String from;
  final List<String> to;
  final String fromLabel, toLabel;
  final bool large;
  const SwapRoute({super.key, required this.from, required this.to, required this.fromLabel, required this.toLabel, this.large = false});

  @override
  Widget build(BuildContext context) {
    Widget side(String caption, Widget tags, String sub, CrossAxisAlignment a) => Expanded(
          child: Column(crossAxisAlignment: a, children: [
            Text(caption, style: context.tt.labelSmall?.copyWith(color: context.cs.onSurfaceVariant, letterSpacing: 0.2)),
            const SizedBox(height: 6),
            tags,
            const SizedBox(height: 6),
            Text(sub, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), textAlign: a == CrossAxisAlignment.end ? TextAlign.right : TextAlign.left),
          ]),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      side('Has', HostelTag(from, large: large), fromLabel, CrossAxisAlignment.start),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Container(
          width: large ? 44 : 34, height: large ? 44 : 34,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: context.cs.outlineVariant)),
          child: Icon(Icons.swap_horiz_rounded, size: large ? 22 : 18, color: context.cs.onSurfaceVariant),
        ),
      ),
      side('Wants', Wrap(alignment: WrapAlignment.end, spacing: 4, runSpacing: 4, children: [for (final h in to) HostelTag(h, large: large)]),
          toLabel, CrossAxisAlignment.end),
    ]);
  }
}

class RequestCard extends StatelessWidget {
  final SwapRequest r;
  final VoidCallback? onTap;
  final bool showOwner, applied, mine, compatible;
  const RequestCard({super.key, required this.r, this.onTap, this.showOwner = true, this.applied = false, this.mine = false, this.compatible = false});

  @override
  Widget build(BuildContext context) {
    final soon = r.expiresAt.difference(DateTime.now()).inHours < 24;
    return Panel(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (showOwner) ...[
            Avatar(r.ownerFirstName ?? 'S', size: 34),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(r.ownerFirstName ?? 'Student', style: context.tt.titleSmall, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                VerifiedBadge(r.ownerVerification ?? 'unverified'),
              ]),
              Text(timeAgo(r.createdAt), style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            ])),
          ] else
            Expanded(child: StatusChip.request(r.effectiveStatus).alignLeft()),
          if (applied) const StatusChip('Applied', Color(0xFF3B6FD8), icon: Icons.check_rounded)
          else if (compatible) const StatusChip('Fits you', Color(0xFF13867A), icon: Icons.bolt_rounded),
        ]),
        const SizedBox(height: 16),
        SwapRoute(from: r.currentHostel, to: r.desiredHostels, fromLabel: r.currentLabel, toLabel: r.desiredLabel),
        if (r.reason != null && r.reason!.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('“${r.reason}”', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.bodyMedium),
        ],
        const SizedBox(height: 14),
        const Divider(),
        const SizedBox(height: 10),
        Row(children: [
          Icon(Icons.schedule_rounded, size: 15, color: soon ? Theme.of(context).colorScheme.error : context.cs.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(expiresIn(r.expiresAt), style: context.tt.bodySmall?.copyWith(
              color: soon ? Theme.of(context).colorScheme.error : context.cs.onSurfaceVariant)),
          const Spacer(),
          if (r.interestCount > 0) ...[
            Icon(Icons.people_alt_outlined, size: 15, color: context.cs.onSurfaceVariant),
            const SizedBox(width: 5),
            Text('${r.interestCount} interested', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ],
          if (mine && r.currentRoom != null) ...[
            const SizedBox(width: 12),
            Icon(Icons.meeting_room_outlined, size: 15, color: context.cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text('Room ${r.currentRoom}', style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
          ],
        ]),
      ]),
    );
  }
}

extension on Widget {
  Widget alignLeft() => Align(alignment: Alignment.centerLeft, child: this);
}
