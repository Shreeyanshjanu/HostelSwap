import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/request_card.dart';

/// Create a new swap request, or edit an existing one (pass [editing]).
class CreateRequestScreen extends ConsumerStatefulWidget {
  final SwapRequest? editing;
  const CreateRequestScreen({super.key, this.editing});
  @override
  ConsumerState<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends ConsumerState<CreateRequestScreen> {
  late final e = widget.editing;
  String? _hostel;
  late bool _ac = e?.currentAc ?? false;
  late int _seater = e?.currentSeater ?? 4;
  late final _room = TextEditingController(text: e?.currentRoom ?? '');
  late final Set<String> _desired = {...?e?.desiredHostels};
  late bool? _wantAc = e?.desiredAc;
  late int? _wantSeater = e?.desiredSeater;
  late final _reason = TextEditingController(text: e?.reason ?? '');
  int _days = 5;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(profileProvider).value;
    final hostels = (ref.watch(hostelsProvider).value ?? const <Hostel>[]).where((h) => me == null || h.gender == me.gender).toList();
    _hostel ??= e?.currentHostel ?? me?.hostel;
    final active = ref.watch(myRequestsProvider).value?.where((r) => r.effectiveStatus == ReqStatus.active || r.status == ReqStatus.matched).length ?? 0;
    final editing = e != null;

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit request' : 'New swap request')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        if (!editing)
          InfoBanner(icon: Icons.info_outline_rounded,
              text: 'You have $active of 5 active requests. Requests expire automatically after at most 5 days.'),
        _section('What you have', 'Your current room. Room number stays private until a swap is confirmed.'),
        if (editing)
          Row(children: [HostelTag(e!.currentHostel, large: true), const SizedBox(width: 10), Text(e!.currentLabel, style: context.tt.bodyMedium)])
        else ...[
          _chips<String>(hostels.map((h) => h.code).toList(), _hostel, (v) => setState(() => _hostel = v)),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Air-cooled')), ButtonSegment(value: true, label: Text('AC'))],
            selected: {_ac}, onSelectionChanged: (s) => setState(() => _ac = s.first)),
          const SizedBox(height: 14),
          Text('Seater', style: context.tt.labelLarge),
          const SizedBox(height: 8),
          _chips<int>([1, 2, 3, 4, 5, 6, 7, 8], _seater, (v) => setState(() => _seater = v ?? _seater), label: (v) => '$v'),
        ],
        const SizedBox(height: 14),
        TextField(controller: _room, maxLength: 12,
            decoration: const InputDecoration(labelText: 'Room number (optional, private)', prefixIcon: Icon(Icons.meeting_room_outlined), counterText: '')),
        _section('Where you want to be', 'Pick up to 6 hostels. Only hostels open to your gender are shown.'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in hostels.where((h) => h.code != (editing ? e!.currentHostel : _hostel) || _wantAc != null || _wantSeater != null))
            FilterChip(label: Text(h.code), selected: _desired.contains(h.code), onSelected: (v) => setState(() {
              if (v && _desired.length < 6) {
                _desired.add(h.code);
              } else {
                _desired.remove(h.code);
              }
            })),
        ]),
        const SizedBox(height: 16),
        Text('Room type', style: context.tt.labelLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('Any'), selected: _wantAc == null, onSelected: (_) => setState(() => _wantAc = null)),
          ChoiceChip(label: const Text('AC'), selected: _wantAc == true, onSelected: (_) => setState(() => _wantAc = true)),
          ChoiceChip(label: const Text('Air-cooled'), selected: _wantAc == false, onSelected: (_) => setState(() => _wantAc = false)),
        ]),
        const SizedBox(height: 16),
        Text('Seater', style: context.tt.labelLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: const Text('Any'), selected: _wantSeater == null, onSelected: (_) => setState(() => _wantSeater = null)),
          for (final s in [1, 2, 3, 4, 5, 6])
            ChoiceChip(label: Text('$s'), selected: _wantSeater == s, onSelected: (_) => setState(() => _wantSeater = s)),
        ]),
        _section('Why do you want to swap?', 'Optional. Visible to other students – keep personal details out.'),
        TextField(controller: _reason, maxLength: 400, maxLines: 3, minLines: 2,
            decoration: const InputDecoration(hintText: 'e.g. Closer to my block, want to room with my branch mates')),
        if (!editing) ...[
          _section('Visible for', 'The request expires automatically.'),
          _chips<int>([1, 2, 3, 4, 5], _days, (v) => setState(() => _days = v ?? 5), label: (v) => '$v day${v > 1 ? 's' : ''}'),
        ],
        const SizedBox(height: 24),
        if (_hostel != null && _desired.isNotEmpty) ...[
          Text('Preview', style: context.tt.labelLarge),
          const SizedBox(height: 8),
          Panel(child: SwapRoute(from: editing ? e!.currentHostel : _hostel!, to: _desired.toList()..sort(),
              fromLabel: '${(editing ? e!.currentAc : _ac) ? 'AC' : 'Air-cooled'} · ${editing ? e!.currentSeater : _seater}-seater',
              toLabel: '${_wantAc == null ? 'AC or air-cooled' : (_wantAc! ? 'AC' : 'Air-cooled')} · ${_wantSeater == null ? 'any seater' : '$_wantSeater-seater'}')),
          const SizedBox(height: 20),
        ],
        AsyncButton(
          label: editing ? 'Save changes' : 'Post request',
          icon: editing ? Icons.check_rounded : Icons.send_rounded,
          onPressed: () async {
            if (_hostel == null || _desired.isEmpty) {
              context.toast('Choose your current hostel and at least one hostel you want.', error: true);
              return;
            }
            final repo = ref.read(repoProvider);
            final room = _room.text.trim().isEmpty ? null : _room.text.trim();
            final reason = _reason.text.trim().isEmpty ? null : _reason.text.trim();
            final ok = await guard(context, () async {
              if (editing) {
                await repo.updateRequest(e!.id, desiredHostels: _desired.toList(), desiredAc: _wantAc, desiredSeater: _wantSeater, reason: reason, room: room);
              } else {
                await repo.createRequest(currentHostel: _hostel!, currentAc: _ac, currentSeater: _seater, room: room,
                    desiredHostels: _desired.toList(), desiredAc: _wantAc, desiredSeater: _wantSeater, reason: reason, days: _days);
              }
            }, success: editing ? 'Request updated' : 'Request posted – we will notify you about interest');
            if (ok && context.mounted) {
              refreshSwaps(ref);
              if (editing) ref.invalidate(requestProvider(e!.id));
              Navigator.pop(context, true);
            }
          },
        ),
      ]),
    );
  }

  Widget _section(String title, String sub) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: context.tt.titleMedium),
          const SizedBox(height: 4),
          Text(sub, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
        ]),
      );

  Widget _chips<T>(List<T> values, T? selected, void Function(T?) onSel, {String Function(T)? label}) => Wrap(
        spacing: 8, runSpacing: 8,
        children: [for (final v in values) ChoiceChip(label: Text(label?.call(v) ?? '$v'), selected: v == selected, onSelected: (_) => onSel(v))],
      );
}
