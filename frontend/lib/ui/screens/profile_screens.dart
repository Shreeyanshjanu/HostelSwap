import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).value;
    final mode = ref.watch(themeModeProvider);
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
        Row(children: [
          Avatar(p.fullName, size: 64),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.fullName, style: context.tt.titleLarge),
            const SizedBox(height: 4),
            Row(children: [HostelTag(p.hostel), const SizedBox(width: 8), VerifiedBadge(p.verification)]),
          ])),
        ]),
        const SizedBox(height: 20),
        if (!p.isVerified)
          const InfoBanner(icon: Icons.shield_outlined, color: AppColors.amber,
              text: 'Unverified account. Other students see this label. University verification will be available in a future update.'),
        const SizedBox(height: 8),
        _Group(title: 'Account', children: [
          _Row(Icons.alternate_email_rounded, 'Email', p.email),
          _Row(Icons.phone_iphone_rounded, 'Mobile', p.phone, note: 'Only shared with confirmed swap partners'),
          _Row(Icons.badge_outlined, 'Registration no.', p.regNo, note: 'Never shown to other students'),
          _Row(p.gender == 'male' ? Icons.man_rounded : Icons.woman_rounded, 'Gender', p.gender == 'male' ? 'Male' : 'Female'),
          _Row(Icons.event_outlined, 'Member since', dateLabel(p.createdAt)),
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit profile'), trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(EditProfileScreen(p: p))),
        ]),
        _Group(title: 'Appearance', children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
                ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {mode}, onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first)),
          ),
        ]),
        _Group(title: 'Support', children: [
          ListTile(leading: const Icon(Icons.menu_book_outlined), title: const Text('Hostel policy library'),
              trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push(const PoliciesScreen())),
          ListTile(leading: const Icon(Icons.help_outline_rounded), title: const Text('Help & support'),
              trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push(const HelpScreen())),
          ListTile(leading: const Icon(Icons.lock_reset_rounded), title: const Text('Change password'),
              trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push(const NewPasswordScreen())),
        ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
          icon: const Icon(Icons.logout_rounded), label: const Text('Sign out'),
          onPressed: () async {
            if (!await confirmDialog(context, title: 'Sign out?', message: 'You can sign back in any time.', confirm: 'Sign out')) return;
            await ref.read(repoProvider).signOut();
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          }),
        const SizedBox(height: 16),
        Center(child: Text('HostelSwap 2.0 · not affiliated with LPU', style: context.tt.bodySmall)),
      ]),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Group({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 8), child: Text(title, style: context.tt.titleSmall)),
        Panel(padding: EdgeInsets.zero, child: Column(children: children)),
      ]);
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final String? note;
  const _Row(this.icon, this.label, this.value, {this.note});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon), title: Text(label, style: context.tt.bodySmall),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: context.tt.bodyLarge),
          if (note != null) Text(note!, style: context.tt.bodySmall),
        ]),
      );
}

class EditProfileScreen extends ConsumerStatefulWidget {
  final Profile p;
  const EditProfileScreen({super.key, required this.p});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.p.fullName);
  late final _phone = TextEditingController(text: widget.p.phone.replaceFirst('+91', ''));
  late String _hostel = widget.p.hostel;

  @override
  Widget build(BuildContext context) {
    final hostels = (ref.watch(hostelsProvider).value ?? const <Hostel>[]).where((h) => h.gender == widget.p.gender).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          TextFormField(controller: _name, validator: V.name, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 14),
          TextFormField(controller: _phone, validator: V.phone, keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91  ')),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: hostels.any((h) => h.code == _hostel) ? _hostel : null,
            decoration: const InputDecoration(labelText: 'Current hostel'),
            items: [for (final h in hostels) DropdownMenuItem(value: h.code, child: Text('${h.code} · ${h.name}'))],
            onChanged: (v) => setState(() => _hostel = v ?? _hostel)),
          const SizedBox(height: 10),
          Text('Gender and registration number can only be changed by support.', style: context.tt.bodySmall),
          const SizedBox(height: 24),
          AsyncButton(label: 'Save', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final ok = await guard(context, () => ref.read(repoProvider).updateProfile(
                fullName: _name.text.trim(), phone: V.normalizePhone(_phone.text), hostel: _hostel), success: 'Profile saved');
            if (ok && context.mounted) { ref.invalidate(profileProvider); Navigator.pop(context); }
          }),
        ]),
      ),
    );
  }
}

final _policiesProvider = FutureProvider.family<List<PolicyArticle>, String>((ref, q) => ref.read(repoProvider).policies(query: q));

class PoliciesScreen extends ConsumerStatefulWidget {
  const PoliciesScreen({super.key});
  @override
  ConsumerState<PoliciesScreen> createState() => _PoliciesScreenState();
}

class _PoliciesScreenState extends ConsumerState<PoliciesScreen> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final list = ref.watch(_policiesProvider(_q));
    return Scaffold(
      appBar: AppBar(title: const Text('Hostel policy library')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'Search: room change, refund, visitors…', prefixIcon: Icon(Icons.search_rounded))),
        ),
        Expanded(child: list.when(
          loading: () => const SkeletonList(height: 90),
          error: (e, _) => ErrorState(e, onRetry: () => ref.invalidate(_policiesProvider(_q))),
          data: (l) => l.isEmpty
              ? const EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found', message: 'Try another word, or ask the assistant.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), itemCount: l.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final a = l[i];
                    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(a.topic.toUpperCase(), style: context.tt.labelSmall?.copyWith(color: context.cs.primary, letterSpacing: 0.6)),
                        const Spacer(),
                        StatusChip(a.official ? 'Official' : 'Unofficial', a.official ? AppColors.teal : AppColors.amber),
                      ]),
                      const SizedBox(height: 8),
                      Text(a.title, style: context.tt.titleSmall),
                      const SizedBox(height: 6),
                      Text(a.summary, style: context.tt.bodyMedium),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => launchUrl(Uri.parse(a.sourceUrl), mode: LaunchMode.externalApplication),
                        child: Text('${a.sourceTitle}${a.page != null ? ' · p. ${a.page}' : ''}  ↗',
                            style: context.tt.bodySmall?.copyWith(color: context.cs.primary)),
                      ),
                    ]));
                  }),
        )),
      ]),
    );
  }
}

class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});
  static const _faq = [
    ('Does HostelSwap change my hostel allotment?', 'No. HostelSwap helps two students find each other and agree. The official change must be requested through UMS → Residential Services → Residential Facilities Booking → Hostel Booking, and is subject to LPU approval and availability.'),
    ('How does matching work?', 'Two requests match only if each student\'s current hostel is on the other\'s wish list, both are the same gender, and room-type preferences fit. The request owner accepts an offer, then both students confirm.'),
    ('When is my phone number shared?', 'Only after both students confirm the match. Your registration number is never shown to other students.'),
    ('Why do requests expire?', 'To keep Browse fresh, every request expires after at most 5 days. You can have up to 5 active requests.'),
    ('What does "Unverified" mean?', 'Entering a registration number does not prove enrolment. Accounts are unverified until university verification is introduced.'),
    ('Is the assistant official?', 'No. It answers from public LPU documents and shows its sources, but it is not an official approval. Always confirm with Residential Services.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Help & support')),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          for (final (q, a) in _faq)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(padding: EdgeInsets.zero, child: ExpansionTile(
                shape: const Border(), collapsedShape: const Border(),
                title: Text(q, style: context.tt.titleSmall),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [Text(a, style: context.tt.bodyMedium)])),
            ),
          const SizedBox(height: 12),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Need help with something else?', style: context.tt.titleSmall),
            const SizedBox(height: 6),
            Text('Report abuse, a fake request, or a bug. We read every report.', style: context.tt.bodyMedium),
            const SizedBox(height: 12),
            OutlinedButton.icon(icon: const Icon(Icons.flag_outlined), label: const Text('Send a report'), onPressed: () async {
              final c = TextEditingController();
              final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
                title: const Text('Report a problem'),
                content: TextField(controller: c, maxLines: 4, maxLength: 1000, decoration: const InputDecoration(hintText: 'Describe the problem')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                  FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(d, true), child: const Text('Send')),
                ]));
              if (ok == true && context.mounted) {
                if (c.text.trim().length < 5) { context.toast('Please add a little more detail.', error: true); return; }
                await guard(context, () => ref.read(repoProvider).report(reason: c.text.trim()), success: 'Report sent');
              }
            }),
          ])),
          const SizedBox(height: 12),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Official contacts', style: context.tt.titleSmall),
            const SizedBox(height: 6),
            Text('For allotment, transfers, fees and refunds contact the Division of Residential Services or your hostel warden, or raise a query in UMS.',
                style: context.tt.bodyMedium),
            const SizedBox(height: 12),
            OutlinedButton.icon(icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('LPU Residential Services'),
                onPressed: () => launchUrl(Uri.parse('https://www.lpu.in/student-services/residence.php'), mode: LaunchMode.externalApplication)),
          ])),
        ]),
      );
}
