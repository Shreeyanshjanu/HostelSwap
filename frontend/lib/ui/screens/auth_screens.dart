import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/providers.dart';
import '../widgets/common.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const LogoMark(),
              const Spacer(),
              Text('Swap rooms\nwithout the\nWhatsApp chaos.', style: context.tt.displaySmall),
              const SizedBox(height: 16),
              Text('For LPU hostel residents. Post a swap, get matched with a compatible student, and confirm together.',
                  style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant)),
              const Spacer(),
              FilledButton(onPressed: () => context.push(const RegisterScreen()), child: const Text('Create account')),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: () => context.push(const SignInScreen()), child: const Text('I already have an account')),
              const SizedBox(height: 16),
              Text('HostelSwap is a student coordination tool. It is not run by LPU and does not change official hostel allotments.',
                  style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant), textAlign: TextAlign.center),
            ]),
          ),
        ),
      );
}

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _pass = TextEditingController();
  bool _obscure = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    try {
      await ref.read(repoProvider).signIn(_email.text.trim(), _pass.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (!mounted) return;
      context.toast(friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
              Text('Welcome back', style: context.tt.headlineMedium),
              const SizedBox(height: 8),
              Text('Sign in with the email you registered with.', style: context.tt.bodyMedium),
              const SizedBox(height: 28),
              TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next, validator: V.email,
                  decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded))),
              const SizedBox(height: 14),
              TextFormField(controller: _pass, obscureText: _obscure, autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done, onFieldSubmitted: (_) => _submit(),
                  validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                  decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure)))),
              Align(alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => context.push(ForgotPasswordScreen(email: _email.text.trim())),
                      child: const Text('Forgot password?'))),
              const SizedBox(height: 12),
              AsyncButton(label: 'Sign in', onPressed: _submit),
              const SizedBox(height: 16),
              Center(child: TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  child: const Text("New here? Create an account"))),
            ]),
          ),
        ),
      );
}

/// Three-step registration: you → university → security.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  int _step = 0;
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>(), GlobalKey<FormState>()];
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController();
  final _reg = TextEditingController(), _pass = TextEditingController(), _pass2 = TextEditingController();
  String? _gender, _hostel;
  bool _agree = false, _obscure = true;

  static const _titles = ['About you', 'Your hostel', 'Secure your account'];

  Future<void> _next() async {
    if (!_forms[_step].currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_step == 1) {
      try {
        final ok = await ref.read(repoProvider).registrationAvailable(_reg.text.trim());
        if (!ok) {
          if (mounted) context.toast('This registration number is already registered. Try signing in.', error: true);
          return;
        }
      } catch (e) {
        if (mounted) context.toast(friendlyError(e), error: true);
        return;
      }
    }
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    if (!_agree) {
      context.toast('Please accept the community guidelines to continue.', error: true);
      return;
    }
    try {
      await ref.read(repoProvider).signUp(email: _email.text.trim(), password: _pass.text, meta: {
        'full_name': _name.text.trim(), 'phone_number': V.normalizePhone(_phone.text),
        'registration_number': _reg.text.trim(), 'hostel_number': _hostel, 'gender': _gender,
      });
      if (!mounted) return;
      ref.invalidate(profileProvider);
      Navigator.of(context).popUntil((r) => r.isFirst); // Root shows the verify-email gate
    } catch (e) {
      if (mounted) context.toast(friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hostels = ref.watch(hostelsProvider);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (did, _) => did ? null : setState(() => _step--),
      child: Scaffold(
        appBar: AppBar(title: Text('Step ${_step + 1} of 3', style: context.tt.labelLarge)),
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(children: [
                for (var i = 0; i < 3; i++)
                  Expanded(child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300), height: 4, margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                    decoration: BoxDecoration(color: i <= _step ? context.cs.primary : context.cs.outlineVariant,
                        borderRadius: BorderRadius.circular(2)))),
              ]),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => FadeTransition(opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a), child: c)),
                child: KeyedSubtree(key: ValueKey(_step), child: _stepBody(hostels)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: AsyncButton(label: _step == 2 ? 'Create account' : 'Continue', onPressed: _next),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stepBody(AsyncValue<List<Hostel>> hostels) {
    final children = <Widget>[
      Text(_titles[_step], style: context.tt.headlineMedium),
      const SizedBox(height: 8),
    ];
    switch (_step) {
      case 0:
        children.addAll([
          Text('Only your first name is shown to other students.', style: context.tt.bodyMedium),
          const SizedBox(height: 24),
          TextFormField(controller: _name, textCapitalization: TextCapitalization.words, validator: V.name,
              textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline_rounded))),
          const SizedBox(height: 14),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone, validator: V.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(14)],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91  ', prefixIcon: Icon(Icons.phone_iphone_rounded),
                  helperText: 'Shared only with a confirmed swap partner')),
          const SizedBox(height: 14),
          TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, validator: V.email,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email address', prefixIcon: Icon(Icons.alternate_email_rounded),
                  helperText: "We'll send a verification link")),
        ]);
      case 1:
        children.addAll([
          Text('Used to match you with eligible hostels.', style: context.tt.bodyMedium),
          const SizedBox(height: 24),
          TextFormField(controller: _reg, keyboardType: TextInputType.number, validator: V.regNo,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
              decoration: const InputDecoration(labelText: 'University registration number', prefixIcon: Icon(Icons.badge_outlined),
                  helperText: 'Never shown to other students')),
          const SizedBox(height: 20),
          Text('Gender', style: context.tt.titleSmall),
          const SizedBox(height: 8),
          FormField<String>(
            initialValue: _gender,
            validator: (_) => _gender == null ? 'Select your gender' : null,
            builder: (f) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'male', label: Text('Male'), icon: Icon(Icons.man_rounded)),
                  ButtonSegment(value: 'female', label: Text('Female'), icon: Icon(Icons.woman_rounded)),
                ],
                emptySelectionAllowed: true, selected: {if (_gender != null) _gender!},
                onSelectionChanged: (s) => setState(() {
                  _gender = s.isEmpty ? null : s.first;
                  _hostel = null;
                  f.didChange(_gender);
                }),
              ),
              if (f.hasError) Padding(padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(f.errorText!, style: TextStyle(color: context.cs.error, fontSize: 12))),
            ]),
          ),
          const SizedBox(height: 20),
          hostels.when(
            data: (list) {
              final opts = list.where((h) => _gender == null || h.gender == _gender).toList();
              return DropdownButtonFormField<String>(
                initialValue: _hostel, validator: (v) => v == null ? 'Select your current hostel' : null,
                decoration: const InputDecoration(labelText: 'Current hostel / block', prefixIcon: Icon(Icons.apartment_rounded)),
                items: [for (final h in opts) DropdownMenuItem(value: h.code, child: Text('${h.code}  ·  ${h.name}'))],
                onChanged: _gender == null ? null : (v) => setState(() => _hostel = v),
                hint: Text(_gender == null ? 'Select gender first' : 'Choose hostel'),
              );
            },
            loading: () => const Skeleton(height: 56, radius: 14),
            error: (e, _) => Text(friendlyError(e), style: TextStyle(color: context.cs.error)),
          ),
          const SizedBox(height: 20),
          const InfoBanner(icon: Icons.shield_outlined,
              text: 'Your account will show as "Unverified". Entering a registration number does not prove enrolment; university verification can be added later.'),
        ]);
      default:
        children.addAll([
          Text('Use at least 8 characters with a number.', style: context.tt.bodyMedium),
          const SizedBox(height: 24),
          TextFormField(controller: _pass, obscureText: _obscure, validator: V.password, autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure)))),
          const SizedBox(height: 14),
          TextFormField(controller: _pass2, obscureText: _obscure,
              validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
              decoration: const InputDecoration(labelText: 'Confirm password', prefixIcon: Icon(Icons.lock_outline_rounded))),
          const SizedBox(height: 16),
          CheckboxListTile(
            value: _agree, onChanged: (v) => setState(() => _agree = v ?? false), contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('I will post genuine requests, respect other students, and follow LPU residential rules.',
                style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurface)),
          ),
        ]);
    }
    return Form(key: _forms[_step], child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 16), children: children));
  }
}

class VerifyEmailScreen extends ConsumerStatefulWidget {
  final String email;
  final bool gate;
  const VerifyEmailScreen({super.key, required this.email, this.gate = false});
  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(actions: [
          TextButton(onPressed: () => ref.read(repoProvider).signOut(), child: const Text('Use another account')),
        ]),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 64, height: 64, decoration: BoxDecoration(color: context.cs.primaryContainer, borderRadius: BorderRadius.circular(20)),
                  child: Icon(Icons.mark_email_unread_outlined, color: context.cs.primary, size: 30)),
              const SizedBox(height: 24),
              Text('Verify your email', style: context.tt.headlineMedium),
              const SizedBox(height: 10),
              Text.rich(TextSpan(style: context.tt.bodyLarge?.copyWith(color: context.cs.onSurfaceVariant), children: [
                const TextSpan(text: 'We sent a verification link to '),
                TextSpan(text: widget.email, style: TextStyle(color: context.cs.onSurface, fontWeight: FontWeight.w600)),
                const TextSpan(text: '. Open it, then come back and tap the button below. Check your spam folder if you can\'t find it.'),
              ])),
              const Spacer(),
              AsyncButton(label: 'Resend email', outlined: true, onPressed: () =>
                  guard(context, () => ref.read(repoProvider).resendVerification(), success: 'Verification email sent')),
              const SizedBox(height: 12),
              AsyncButton(label: "I've verified my email", onPressed: () async {
                final ok = await ref.read(repoProvider).reloadVerified();
                if (!context.mounted) return;
                if (ok) {
                  ref.invalidate(authStateProvider);
                  ref.invalidate(profileProvider);
                } else {
                  context.toast('Not verified yet. Open the link in the email first.', error: true);
                }
              }),
            ]),
          ),
        ),
      );
}
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String email;
  const ForgotPasswordScreen({super.key, this.email = ''});
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  bool _sent = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
              Text('Reset password', style: context.tt.headlineMedium),
              const SizedBox(height: 8),
              Text(_sent ? 'If an account exists for that email, a reset link is on its way. Open it, set a new password, then sign in.'
                  : "Enter your email and we'll send you a reset link.", style: context.tt.bodyMedium),
              const SizedBox(height: 24),
              TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, validator: V.email,
                  decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded))),
              const SizedBox(height: 20),
              AsyncButton(label: _sent ? 'Send again' : 'Send reset link', onPressed: () async {
                if (!_form.currentState!.validate()) return;
                final ok = await guard(context, () => ref.read(repoProvider).sendPasswordReset(_email.text.trim()));
                if (ok && mounted) setState(() => _sent = true);
              }),
            ]),
          ),
        ),
      );
}

class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});
  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _cur = TextEditingController(), _p = TextEditingController();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Change password')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            TextFormField(controller: _cur, obscureText: true, validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
                decoration: const InputDecoration(labelText: 'Current password', prefixIcon: Icon(Icons.lock_outline_rounded))),
            const SizedBox(height: 14),
            TextFormField(controller: _p, obscureText: true, validator: V.password,
                decoration: const InputDecoration(labelText: 'New password', prefixIcon: Icon(Icons.lock_reset_rounded))),
            const SizedBox(height: 20),
            AsyncButton(label: 'Update password', onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final ok = await guard(context, () => ref.read(repoProvider).updatePassword(_cur.text, _p.text), success: 'Password updated');
              if (ok && context.mounted) Navigator.pop(context);
            }),
          ]),
        ),
      );
}