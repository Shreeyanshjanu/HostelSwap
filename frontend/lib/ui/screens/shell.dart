import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import 'assistant_screen.dart';
import 'browse_screen.dart';
import 'home_screen.dart';
import 'swaps_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => AppShellState();
}

class AppShellState extends ConsumerState<AppShell> {
  int index = 0;
  void go(int i) => setState(() => index = i);

  @override
  Widget build(BuildContext context) {
    final incoming = ref.watch(incomingProvider).maybeWhen(
        data: (l) => l.where((i) => i.status == 'pending').length, orElse: () => 0);
    final pages = [HomeScreen(onNavigate: go), const BrowseScreen(), const SwapsScreen(), const AssistantScreen()];
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: go,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.travel_explore_outlined), selectedIcon: Icon(Icons.travel_explore_rounded), label: 'Browse'),
          NavigationDestination(
              icon: Badge(isLabelVisible: incoming > 0, label: Text('$incoming'), child: const Icon(Icons.swap_horizontal_circle_outlined)),
              selectedIcon: const Icon(Icons.swap_horizontal_circle_rounded), label: 'My swaps'),
          const NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome_rounded), label: 'Assistant'),
        ],
      ),
    );
  }
}
