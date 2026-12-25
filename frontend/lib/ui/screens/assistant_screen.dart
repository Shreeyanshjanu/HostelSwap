import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import 'profile_screens.dart';

class _Turn {
  final bool user;
  final String text;
  final AssistantReply? reply;
  final bool error;
  _Turn.user(this.text) : user = true, reply = null, error = false;
  _Turn.bot(AssistantReply r) : user = false, text = r.answer, reply = r, error = false;
  _Turn.err(this.text) : user = false, reply = null, error = true;
}

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});
  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _turns = <_Turn>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  static const _suggestions = [
    'Can I change my hostel room? Is there a fee?',
    'How does a downgrade of hostel seat work?',
    'What is the refund policy for hostel charges?',
    'Which electrical items are allowed in rooms?',
    'What happens if my roommate leaves?',
  ];

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || _busy) return;
    final history = <Map<String, String>>[
      for (final t in _turns.where((t) => !t.error).toList().reversed.take(6).toList().reversed)
        {'role': t.user ? 'user' : 'assistant', 'content': t.text},
    ];
    setState(() { _turns.add(_Turn.user(q)); _busy = true; });
    _text.clear();
    _scrollDown();
    try {
      final r = await ref.read(repoProvider).ask(q, history);
      if (mounted) setState(() => _turns.add(_Turn.bot(r)));
    } catch (e) {
      if (mounted) setState(() => _turns.add(_Turn.err(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollDown();
    }
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hostel assistant'),
        actions: [
          IconButton(tooltip: 'Policy library', icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => context.push(const PoliciesScreen())),
          if (_turns.isNotEmpty) IconButton(tooltip: 'New chat', icon: const Icon(Icons.refresh_rounded), onPressed: () => setState(_turns.clear)),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: _turns.isEmpty
              ? ListView(padding: const EdgeInsets.all(20), children: [
                  Container(
                    width: 56, height: 56,
                    decoration: BoxDecoration(color: context.cs.secondaryContainer, borderRadius: BorderRadius.circular(18)),
                    child: Icon(Icons.auto_awesome_rounded, color: context.cs.onSecondaryContainer)),
                  const SizedBox(height: 16),
                  Text('Ask about LPU hostel rules', style: context.tt.headlineSmall),
                  const SizedBox(height: 8),
                  Text('Answers come only from indexed LPU documents, with the source and page. If it isn\'t in the documents, I\'ll say so.',
                      style: context.tt.bodyMedium),
                  const SizedBox(height: 20),
                  for (final s in _suggestions) Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(onTap: () => _ask(s), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(children: [
                          Expanded(child: Text(s, style: context.tt.bodyLarge)),
                          Icon(Icons.north_east_rounded, size: 18, color: context.cs.onSurfaceVariant),
                        ])),
                  ),
                  const SizedBox(height: 12),
                  const InfoBanner(icon: Icons.info_outline_rounded,
                      text: 'Informational only – not an official LPU approval. Confirm important decisions with Residential Services.'),
                ])
              : ListView.builder(
                  controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: _turns.length + (_busy ? 1 : 0),
                  itemBuilder: (_, i) => i == _turns.length ? const _Typing() : _Bubble(t: _turns[i], onRetry: () {
                    final lastQ = _turns.lastWhere((t) => t.user).text;
                    setState(() => _turns.removeLast());
                    _turns.removeLast();
                    _ask(lastQ);
                  })),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.cs.outlineVariant))),
            child: Row(children: [
              Expanded(child: TextField(
                controller: _text, minLines: 1, maxLines: 4, maxLength: 800, onSubmitted: _ask, textInputAction: TextInputAction.send,
                decoration: const InputDecoration(hintText: 'Ask a hostel policy question', counterText: '',
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12)))),
              const SizedBox(width: 6),
              IconButton.filled(onPressed: _busy ? null : () => _ask(_text.text), icon: const Icon(Icons.arrow_upward_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Turn t;
  final VoidCallback onRetry;
  const _Bubble({required this.t, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (t.user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(18)),
          child: Text(t.text, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35)),
        ),
      );
    }
    if (t.error) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 32),
        child: Panel(child: Row(children: [
          Icon(Icons.wifi_off_rounded, color: context.cs.error),
          const SizedBox(width: 10),
          Expanded(child: Text(t.text, style: context.tt.bodyMedium)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ])),
      );
    }
    final r = t.reply!;
    final (label, color, icon) = switch (r.status) {
      'answered' when r.verified => ('Based on official LPU documents', AppColors.teal, Icons.verified_outlined),
      'answered' || 'partial' => ('Partly verified – check sources', AppColors.amber, Icons.info_outline_rounded),
      'extractive' => ('Relevant passages (AI unavailable)', AppColors.amber, Icons.description_outlined),
      _ => ('Not found in documents', AppColors.red, Icons.help_outline_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 20),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          SelectableText(r.answer, style: context.tt.bodyLarge),
          if (r.citations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Sources', style: context.tt.labelLarge),
            const SizedBox(height: 6),
            for (final c in r.citations) _CitationTile(c),
          ],
        ]),
      ),
    );
  }
}

class _CitationTile extends StatelessWidget {
  final Citation c;
  const _CitationTile(this.c);
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => showModalBottomSheet(context: context, builder: (_) => SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('[${c.n}] ${c.title}', style: context.tt.titleMedium),
            const SizedBox(height: 4),
            Text('${c.official ? 'Official LPU document' : 'Unofficial source'}${c.page != null ? ' · page ${c.page}' : ''}', style: context.tt.bodySmall),
            const SizedBox(height: 12),
            Text('${c.snippet}…', style: context.tt.bodyMedium),
            const SizedBox(height: 16),
            OutlinedButton.icon(icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('Open source'),
                onPressed: () => launchUrl(Uri.parse(c.url), mode: LaunchMode.externalApplication)),
          ]),
        ))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22, height: 22, alignment: Alignment.center,
              decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
              child: Text('${c.n}', style: context.tt.labelSmall)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurface), maxLines: 2, overflow: TextOverflow.ellipsis),
              Text('${c.official ? 'Official' : 'Unofficial'}${c.page != null ? ' · p. ${c.page}' : ''}', style: context.tt.bodySmall),
            ])),
          ]),
        ),
      );
}

class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: context.cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(18)),
          child: AnimatedBuilder(animation: _c, builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++) Container(
              margin: const EdgeInsets.symmetric(horizontal: 2), width: 7, height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle,
                  color: context.cs.onSurfaceVariant.withValues(alpha: 0.3 + 0.7 * (((_c.value * 3 - i) % 3) < 1 ? 1 : 0)))),
            const SizedBox(width: 8),
            Text('Searching LPU documents…', style: context.tt.bodySmall),
          ])),
        ),
      );
}
