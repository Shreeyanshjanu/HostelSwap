import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/theme.dart';
import 'state/providers.dart';
import 'ui/screens/auth_screens.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/profile_setup_screen.dart';
import 'ui/screens/shell.dart';
import 'ui/widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await Firebase.initializeApp(); // config from android/app/google-services.json
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(child: HostelSwapApp(onboarded: prefs.getBool('onboarded') ?? false)));
}

class HostelSwapApp extends ConsumerWidget {
  final bool onboarded;
  const HostelSwapApp({super.key, required this.onboarded});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        title: 'HostelSwap',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        home: Root(onboarded: onboarded),
      );
}

/// splash -> onboarding -> auth -> email verification -> profile setup -> app.
class Root extends ConsumerStatefulWidget {
  final bool onboarded;
  const Root({super.key, required this.onboarded});
  @override
  ConsumerState<Root> createState() => _RootState();
}

class _RootState extends ConsumerState<Root> {
  late bool _onboarded = widget.onboarded;
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 900), () => mounted ? setState(() => _splashDone = true) : null);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final user = auth.value ?? FirebaseAuth.instance.currentUser;
    Widget child;
    if (!_splashDone || auth.isLoading && !auth.hasValue) {
      child = const SplashScreen();
    } else if (!_onboarded && user == null) {
      child = OnboardingScreen(onDone: () async {
        (await SharedPreferences.getInstance()).setBool('onboarded', true);
        setState(() => _onboarded = true);
      });
    } else if (user == null) {
      child = const WelcomeScreen();
    } else if (!user.emailVerified) {
      child = VerifyEmailScreen(email: user.email ?? '', gate: true);
    } else {
      child = ref.watch(profileProvider).when(
            data: (p) => p == null ? const ProfileSetupScreen() : const AppShell(),
            loading: () => const SplashScreen(),
            error: (e, _) => Scaffold(body: ErrorState(e, onRetry: () => ref.invalidate(profileProvider))),
          );
    }
    return AnimatedSwitcher(
        duration: const Duration(milliseconds: 350), child: KeyedSubtree(key: ValueKey(child.runtimeType), child: child));
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.85, end: 1), duration: const Duration(milliseconds: 700), curve: Curves.easeOutBack,
            builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: v, child: child)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const LogoMark(size: 72),
              const SizedBox(height: 18),
              Text('HostelSwap', style: context.tt.headlineSmall),
              const SizedBox(height: 4),
              Text('Room swaps, sorted.', style: context.tt.bodyMedium),
            ]),
          ),
        ),
      );
}
