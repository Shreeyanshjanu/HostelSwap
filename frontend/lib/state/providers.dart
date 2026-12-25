import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/models.dart';
import '../data/repository.dart';

final repoProvider = Provider<Repository>((_) => Repository());

/// Auth state stream (session persistence handled by supabase_flutter).
final authStateProvider = StreamProvider<User?>((ref) => FirebaseAuth.instance.userChanges());

final profileProvider = FutureProvider<Profile?>((ref) async {
  ref.watch(authStateProvider);
  return ref.read(repoProvider).myProfile();
});

final hostelsProvider = FutureProvider<List<Hostel>>((ref) => ref.read(repoProvider).hostels());

class FeedFilter {
  final String? hostel, desired;
  final bool? ac;
  final int? seater;
  final bool compatibleOnly;
  const FeedFilter({this.hostel, this.desired, this.ac, this.seater, this.compatibleOnly = false});
  FeedFilter copyWith({Object? hostel = _k, Object? desired = _k, Object? ac = _k, Object? seater = _k, bool? compatibleOnly}) =>
      FeedFilter(
          hostel: hostel == _k ? this.hostel : hostel as String?,
          desired: desired == _k ? this.desired : desired as String?,
          ac: ac == _k ? this.ac : ac as bool?,
          seater: seater == _k ? this.seater : seater as int?,
          compatibleOnly: compatibleOnly ?? this.compatibleOnly);
  int get activeCount => [hostel, desired, ac, seater].where((e) => e != null).length + (compatibleOnly ? 1 : 0);
  static const _k = Object();
}

class FeedFilterNotifier extends Notifier<FeedFilter> {
  @override
  FeedFilter build() => const FeedFilter();
  void set(FeedFilter f) => state = f;
}

final feedFilterProvider = NotifierProvider<FeedFilterNotifier, FeedFilter>(FeedFilterNotifier.new);

final feedProvider = FutureProvider<List<SwapRequest>>((ref) async {
  final f = ref.watch(feedFilterProvider);
  final repo = ref.read(repoProvider);
  final me = await ref.watch(profileProvider.future);
  if (me == null) return [];
  var list = await repo.feed(gender: me.gender, hostel: f.hostel, desired: f.desired, ac: f.ac, seater: f.seater);
  list = list.where((r) => r.ownerId != repo.uid).toList();
  if (f.compatibleOnly) {
    list = list.where((r) => r.desiredHostels.contains(me.hostel)).toList();
  }
  return list;
});

final myRequestsProvider = FutureProvider<List<SwapRequest>>((ref) => ref.read(repoProvider).myRequests());
final appliedIdsProvider = FutureProvider<Set<String>>((ref) => ref.read(repoProvider).appliedRequestIds());
final incomingProvider = FutureProvider<List<Interest>>((ref) => ref.read(repoProvider).incomingInterests());
final outgoingProvider = FutureProvider<List<Interest>>((ref) => ref.read(repoProvider).outgoingInterests());
final matchesProvider = FutureProvider<List<Match>>((ref) => ref.read(repoProvider).matches());
final requestProvider = FutureProvider.family<SwapRequest?, String>((ref, id) => ref.read(repoProvider).requestById(id));
final candidatesProvider = FutureProvider.family<List<MatchCandidate>, String>((ref, id) => ref.read(repoProvider).findMatches(id));

final conversationsProvider = StreamProvider<List<Conversation>>((ref) => ref.read(repoProvider).conversations());
final notificationsProvider = StreamProvider<List<AppNotification>>((ref) => ref.read(repoProvider).notifications());
final unreadNotificationsProvider = Provider<int>((ref) =>
    ref.watch(notificationsProvider).maybeWhen(data: (l) => l.where((n) => n.unread).length, orElse: () => 0));
final unreadChatsProvider = Provider<int>((ref) {
  final uid = ref.read(repoProvider).uid;
  return ref.watch(conversationsProvider).maybeWhen(
      data: (l) => uid == null ? 0 : l.where((c) => c.unreadFor(uid)).length, orElse: () => 0);
});

/// Refresh everything related to swaps after a mutation.
void refreshSwaps(WidgetRef ref) {
  ref.invalidate(feedProvider);
  ref.invalidate(myRequestsProvider);
  ref.invalidate(appliedIdsProvider);
  ref.invalidate(incomingProvider);
  ref.invalidate(outgoingProvider);
  ref.invalidate(matchesProvider);
}

// ---------------- Theme mode (persisted) ----------------
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    SharedPreferences.getInstance().then((p) {
      final v = p.getString('theme_mode');
      if (v != null) state = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
    });
    return ThemeMode.system;
  }

  Future<void> set(ThemeMode m) async {
    state = m;
    (await SharedPreferences.getInstance()).setString('theme_mode', m.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
