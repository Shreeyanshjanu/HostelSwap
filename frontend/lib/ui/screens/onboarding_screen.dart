import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../widgets/common.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _i = 0;
  static const _pages = [
    (Icons.swap_horiz_rounded, 'Find your swap partner', 'Post what you have and where you want to be. HostelSwap finds students whose move is the mirror of yours.'),
    (Icons.handshake_rounded, 'Both sides confirm', 'A match only happens when both requests fit and both students confirm. Your number stays hidden until then.'),
    (Icons.menu_book_rounded, 'Know the rules first', 'Ask the hostel assistant about LPU room-change and residential policies – every answer cites the official document.'),
  ];

  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(alignment: Alignment.topRight,
              child: TextButton(onPressed: widget.onDone, child: const Text('Skip'))),
          Expanded(
            child: PageView.builder(
              controller: _pc, itemCount: _pages.length, onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final (icon, title, body) = _pages[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _Illustration(icon: icon, index: i),
                    const SizedBox(height: 48),
                    Text(title, style: context.tt.headlineMedium),
                    const SizedBox(height: 12),
                    Text(body, style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant)),
                  ]),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
            child: Row(children: [
              for (var k = 0; k < _pages.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250), margin: const EdgeInsets.only(right: 6), height: 6,
                  width: k == _i ? 22 : 6,
                  decoration: BoxDecoration(color: k == _i ? AppColors.brand : context.cs.outlineVariant, borderRadius: BorderRadius.circular(3))),
              const Spacer(),
              SizedBox(
                width: 150,
                child: FilledButton(
                  onPressed: () => last ? widget.onDone() : _pc.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
                  child: Text(last ? 'Get started' : 'Next')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  final IconData icon;
  final int index;
  const _Illustration({required this.icon, required this.index});
  @override
  Widget build(BuildContext context) {
    final colors = [AppColors.brand, AppColors.teal, const Color(0xFF3B6FD8)];
    final c = colors[index];
    return SizedBox(
      height: 220, width: double.infinity,
      child: Stack(children: [
        Positioned.fill(child: Container(decoration: BoxDecoration(
            color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(32)))),
        Positioned(left: 24, top: 28, child: _chip(context, index == 0 ? 'BH-2' : (index == 1 ? 'Confirmed' : 'Source · p.18'), c)),
        Positioned(right: 24, bottom: 28, child: _chip(context, index == 0 ? 'BH-5' : (index == 1 ? '2 of 2' : 'Official'), c)),
        Center(child: Container(
          width: 96, height: 96,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(30)),
          child: Icon(icon, color: Colors.white, size: 48))),
      ]),
    );
  }

  Widget _chip(BuildContext context, String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: context.cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.cs.outlineVariant)),
        child: Text(t, style: context.tt.labelLarge?.copyWith(color: c)),
      );
}
