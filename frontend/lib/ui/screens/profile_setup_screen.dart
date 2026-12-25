import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/validators.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';

/// Shown when a signed-in user has no profile row yet (e.g. older accounts).
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _reg = TextEditingController();
  String? _gender, _hostel;

  @override
  Widget build(BuildContext context) {
    final hostels = ref.watch(hostelsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Set up your profile'), actions: [
        TextButton(onPressed: () => ref.read(repoProvider).signOut(), child: const Text('Sign out')),
      ]),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Text('A few details so we can match you with eligible hostels.', style: context.tt.bodyMedium),
          const SizedBox(height: 24),
          TextFormField(controller: _name, validator: V.name, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 14),
          TextFormField(controller: _phone, validator: V.phone, keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91  ')),
          const SizedBox(height: 14),
          TextFormField(controller: _reg, validator: V.regNo, keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
              decoration: const InputDecoration(labelText: 'Registration number')),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _gender, validator: (v) => v == null ? 'Required' : null,
            decoration: const InputDecoration(labelText: 'Gender'),
            items: const [DropdownMenuItem(value: 'male', child: Text('Male')), DropdownMenuItem(value: 'female', child: Text('Female'))],
            onChanged: (v) => setState(() { _gender = v; _hostel = null; })),
          const SizedBox(height: 14),
          hostels.maybeWhen(
            data: (l) => DropdownButtonFormField<String>(
              key: ValueKey(_gender), initialValue: _hostel, validator: (v) => v == null ? 'Required' : null,
              decoration: const InputDecoration(labelText: 'Current hostel'),
              items: [for (final h in l.where((h) => h.gender == _gender)) DropdownMenuItem(value: h.code, child: Text(h.code))],
              onChanged: (v) => setState(() => _hostel = v)),
            orElse: () => const Skeleton(height: 56)),
          const SizedBox(height: 24),
          AsyncButton(label: 'Save and continue', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final ok = await guard(context, () => ref.read(repoProvider).createProfile({
              'full_name': _name.text.trim(), 'phone_number': V.normalizePhone(_phone.text),
              'registration_number': _reg.text.trim(), 'gender': _gender, 'hostel_number': _hostel}));
            if (ok) ref.invalidate(profileProvider);
          }),
        ]),
      ),
    );
  }
}
