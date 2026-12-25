import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';

extension Ctx on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;

  void toast(String msg, {bool error = false, bool success = false}) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Icon(error ? Icons.error_outline_rounded : (success ? Icons.check_circle_rounded : Icons.info_outline_rounded),
              color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ]),
        backgroundColor: error ? AppColors.red : (success ? AppColors.teal : AppColors.ink),
      ));
  }

  Future<T?> push<T>(Widget page) => Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));
}

/// Runs an async action with error toast; returns true on success.
Future<bool> guard(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) context.toast(success, success: true);
    return true;
  } catch (e) {
    if (context.mounted) context.toast(friendlyError(e), error: true);
    return false;
  }
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirm = 'Confirm', bool destructive = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44),
              backgroundColor: destructive ? AppColors.red : null),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm)),
      ],
    ),
  );
  return r ?? false;
}

/// Primary button with built-in loading state.
class AsyncButton extends StatefulWidget {
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;
  const AsyncButton({super.key, required this.label, this.onPressed, this.icon, this.outlined = false});
  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4,
            color: widget.outlined ? context.cs.primary : Colors.white))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
          ]);
    final onTap = widget.onPressed == null || _busy
        ? null
        : () async {
            setState(() => _busy = true);
            try {
              await widget.onPressed!();
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          };
    return widget.outlined ? OutlinedButton(onPressed: onTap, child: child) : FilledButton(onPressed: onTap, child: child);
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 12, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: context.tt.titleMedium)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final String? action;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(24)),
              child: Icon(icon, size: 32, color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, style: context.tt.bodyMedium, textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 20),
              SizedBox(width: 220, child: FilledButton(onPressed: onAction, child: Text(action!))),
            ],
          ]),
        ),
      );
}

class ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorState(this.error, {super.key, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyState(
      icon: Icons.cloud_off_rounded, title: "Couldn't load this", message: friendlyError(error),
      action: 'Try again', onAction: onRetry);
}

/// Skeleton loader with a soft pulse.
class Skeleton extends StatefulWidget {
  final double height;
  final double radius;
  const Skeleton({super.key, this.height = 120, this.radius = Radii.l});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: Container(height: widget.height,
            decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(widget.radius))),
      );
}

class SkeletonList extends StatelessWidget {
  final int count;
  final double height;
  const SkeletonList({super.key, this.count = 4, this.height = 132});
  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: const EdgeInsets.all(20), physics: const NeverScrollableScrollPhysics(), shrinkWrap: true,
        itemCount: count, separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => Skeleton(height: height));
}

/// Hostel code badge, e.g. "BH-3".
class HostelTag extends StatelessWidget {
  final String code;
  final bool large;
  const HostelTag(this.code, {super.key, this.large = false});
  @override
  Widget build(BuildContext context) {
    final girls = code.startsWith('GH');
    final bg = girls ? context.cs.secondaryContainer : context.cs.primaryContainer;
    final fg = girls ? context.cs.onSecondaryContainer : context.cs.onPrimaryContainer;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 10, vertical: large ? 8 : 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.s)),
      child: Text(code, style: (large ? context.tt.titleMedium : context.tt.labelLarge)?.copyWith(color: fg, fontWeight: FontWeight.w700)),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const StatusChip(this.label, this.color, {super.key, this.icon});

  factory StatusChip.request(ReqStatus s) => switch (s) {
        ReqStatus.active => const StatusChip('Active', AppColors.teal, icon: Icons.circle),
        ReqStatus.matched => const StatusChip('Awaiting confirmation', AppColors.amber, icon: Icons.hourglass_top_rounded),
        ReqStatus.confirmed => const StatusChip('Confirmed', AppColors.teal, icon: Icons.verified_rounded),
        ReqStatus.completed => const StatusChip('Completed', AppColors.ink3, icon: Icons.task_alt_rounded),
        ReqStatus.cancelled => const StatusChip('Cancelled', AppColors.ink3, icon: Icons.block_rounded),
        ReqStatus.expired => const StatusChip('Expired', AppColors.red, icon: Icons.timer_off_rounded),
      };

  factory StatusChip.interest(String s) => switch (s) {
        'pending' => const StatusChip('Interested', AppColors.amber, icon: Icons.schedule_rounded),
        'accepted' => const StatusChip('Match found', AppColors.teal, icon: Icons.handshake_rounded),
        'declined' => const StatusChip('Declined', AppColors.ink3, icon: Icons.close_rounded),
        _ => const StatusChip('Withdrawn', AppColors.ink3, icon: Icons.undo_rounded),
      };

  factory StatusChip.match(String s) => switch (s) {
        'awaiting_confirmation' => const StatusChip('Awaiting confirmation', AppColors.amber, icon: Icons.hourglass_top_rounded),
        'confirmed' => const StatusChip('Confirmed', AppColors.teal, icon: Icons.verified_rounded),
        'completed' => const StatusChip('Completed', AppColors.ink3, icon: Icons.task_alt_rounded),
        _ => const StatusChip('Cancelled', AppColors.ink3, icon: Icons.block_rounded),
      };

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: icon == Icons.circle ? 7 : 13, color: color), const SizedBox(width: 5)],
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

class VerifiedBadge extends StatelessWidget {
  final String status;
  const VerifiedBadge(this.status, {super.key});
  @override
  Widget build(BuildContext context) => status == 'verified'
      ? const Tooltip(message: 'University-verified student', child: Icon(Icons.verified_rounded, size: 16, color: AppColors.teal))
      : Tooltip(message: 'Not yet verified by the university',
          child: Text('Unverified', style: TextStyle(fontSize: 11, color: context.cs.onSurfaceVariant, fontWeight: FontWeight.w600)));
}

class Avatar extends StatelessWidget {
  final String name;
  final double size;
  const Avatar(this.name, {super.key, this.size = 40});
  static const _palette = [Color(0xFFE4572E), Color(0xFF13867A), Color(0xFF3B6FD8), Color(0xFFC98A0C), Color(0xFF8D5BD0), Color(0xFF2F8F4E)];
  @override
  Widget build(BuildContext context) {
    final c = _palette[name.codeUnits.fold<int>(0, (a, b) => a + b) % _palette.length];
    final initials = name.trim().isEmpty ? '?' : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(size * 0.34)),
      child: Text(initials, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: size * 0.38)),
    );
  }
}

/// Bordered surface used everywhere for cards.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});
  @override
  Widget build(BuildContext context) => Material(
        color: color ?? context.cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l), side: BorderSide(color: context.cs.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class InfoBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  const InfoBanner({super.key, required this.icon, required this.text, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(Radii.m)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurface, height: 1.4))),
      ]),
    );
  }
}

/// Small logo mark: two arrows forming a swap, drawn with icons.
class LogoMark extends StatelessWidget {
  final double size;
  const LogoMark({super.key, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(size * 0.3)),
        child: Icon(Icons.swap_horiz_rounded, color: Colors.white, size: size * 0.62),
      );
}
