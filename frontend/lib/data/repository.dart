import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;

import '../core/env.dart';
import 'models.dart';

/// User-facing error with a readable message.
class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}

String friendlyError(Object e) {
  if (e is AppException) return e.message;
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' || 'invalid-login-credentials' => 'Incorrect email or password.',
      'email-already-in-use' => 'An account with this email already exists. Try signing in.',
      'invalid-email' => 'Enter a valid email address.',
      'weak-password' => 'Choose a stronger password (at least 8 characters with a number).',
      'too-many-requests' => 'Too many attempts. Please wait a minute and try again.',
      'network-request-failed' => 'No connection. Check your internet and try again.',
      'requires-recent-login' => 'For security, sign out and sign in again, then retry.',
      'user-disabled' => 'This account has been disabled. Contact support.',
      _ => e.message ?? 'Authentication failed.',
    };
  }
  if (e is FirebaseException) {
    if (e.code == 'permission-denied') return 'You are not allowed to see this.';
    if (e.code == 'unavailable') return 'No connection. Check your internet and try again.';
    return e.message ?? 'Something went wrong.';
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
    return 'No connection. Check your internet and try again.';
  }
  if (s.contains('TimeoutException')) return 'The server took too long to respond. Please try again.';
  return 'Something went wrong. Please try again.';
}

class Repository {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: Env.firestoreDatabaseId);
  String? get uid => _auth.currentUser?.uid;
  User? get authUser => _auth.currentUser;

  // ---------------- Backend API ----------------
  Future<dynamic> _api(String method, String path, {Map<String, dynamic>? body, bool auth = true}) async {
    final headers = {'Content-Type': 'application/json'};
    if (auth) {
      final token = await _auth.currentUser?.getIdToken();
      if (token == null) throw AppException('Please sign in again.');
      headers['Authorization'] = 'Bearer $token';
    }
    final uri = Uri.parse('${Env.apiBaseUrl}$path');
    final http.Response res;
    try {
      final enc = body == null ? null : jsonEncode(body);
      res = await switch (method) {
        'GET' => http.get(uri, headers: headers),
        'PATCH' => http.patch(uri, headers: headers, body: enc),
        'DELETE' => http.delete(uri, headers: headers),
        _ => http.post(uri, headers: headers, body: enc),
      }.timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw AppException('The server took too long to respond. Please try again.');
    } catch (_) {
      throw AppException('Cannot reach the HostelSwap server. Check your connection and try again.');
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw AppException('Unexpected server response (${res.statusCode}).');
    }
    if (j['ok'] != true) throw AppException(j['error']?['message'] ?? 'Request failed.');
    return j['data'];
  }

  // ---------------- Auth ----------------
  Future<bool> registrationAvailable(String reg) async =>
      (await _api('GET', '/v1/registration/$reg/available', auth: false))['available'] == true;

  /// Creates the Firebase account, the profile (server-validated) and sends the verification email.
  Future<void> signUp({required String email, required String password, required Map<String, dynamic> meta}) async {
    if (!await registrationAvailable(meta['registration_number'])) {
      throw AppException('This registration number is already registered. Sign in or contact support.');
    }
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    try {
      await cred.user!.updateDisplayName(meta['full_name']);
      await _api('POST', '/v1/profile', body: meta);
    } catch (e) {
      await cred.user?.delete(); // roll back so the student can retry cleanly
      rethrow;
    }
    await cred.user!.sendEmailVerification();
  }

  Future<void> resendVerification() async => _auth.currentUser?.sendEmailVerification();
  Future<bool> reloadVerified() async {
    await _auth.currentUser?.reload();
    final ok = _auth.currentUser?.emailVerified ?? false;
    if (ok) await _auth.currentUser?.getIdToken(true); // refresh claims for the API
    return ok;
  }

  Future<void> signIn(String email, String password) => _auth.signInWithEmailAndPassword(email: email, password: password);
  Future<void> signOut() => _auth.signOut();
  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email);
  Future<void> updatePassword(String current, String next) async {
    final u = _auth.currentUser!;
    await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: current));
    await u.updatePassword(next);
  }

  // ---------------- Profile ----------------
  Future<Profile?> myProfile() async {
    if (uid == null) return null;
    final d = await _db.collection('profiles').doc(uid).get();
    return d.exists ? Profile.fromJson(d.data()!) : null;
  }

  Future<void> createProfile(Map<String, dynamic> data) async => _api('POST', '/v1/profile', body: data);
  Future<void> updateProfile({required String fullName, required String phone, required String hostel}) async =>
      _api('PATCH', '/v1/profile', body: {'full_name': fullName, 'phone_number': phone, 'hostel_number': hostel});

  Future<List<Hostel>> hostels() async {
    final q = await _db.collection('hostels').get();
    final l = q.docs.map((d) => Hostel.fromJson(d.data())).toList();
    int n(String c) => int.tryParse(c.split('-').last) ?? 0;
    l.sort((a, b) => a.gender == b.gender ? n(a.code).compareTo(n(b.code)) : b.gender.compareTo(a.gender));
    return l;
  }

  // ---------------- Requests ----------------
  Future<List<SwapRequest>> feed({required String gender, String? hostel, String? desired, bool? ac, int? seater}) async {
    final q = await _db.collection('swap_requests').where('status', isEqualTo: 'active').where('gender', isEqualTo: gender).get();
    final now = DateTime.now();
    var l = q.docs.map((d) => SwapRequest.fromJson(d.data())).where((r) => r.expiresAt.isAfter(now)).toList();
    if (hostel != null) l = l.where((r) => r.currentHostel == hostel).toList();
    if (desired != null) l = l.where((r) => r.desiredHostels.contains(desired)).toList();
    if (ac != null) l = l.where((r) => r.currentAc == ac).toList();
    if (seater != null) l = l.where((r) => r.currentSeater == seater).toList();
    l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  Future<SwapRequest?> requestById(String id) async {
    final d = await _db.collection('swap_requests').doc(id).get();
    if (!d.exists) return null;
    final data = d.data()!;
    if (data['owner_id'] == uid) {
      final p = await _db.collection('swap_private').doc(id).get();
      data['current_room'] = p.data()?['current_room'];
    }
    return SwapRequest.fromJson(data);
  }

  Future<List<SwapRequest>> myRequests() async {
    final q = await _db.collection('swap_requests').where('owner_id', isEqualTo: uid).get();
    final priv = await _db.collection('swap_private').where('owner_id', isEqualTo: uid).get();
    final rooms = {for (final p in priv.docs) p.id: p.data()['current_room']};
    final l = q.docs.map((d) => SwapRequest.fromJson({...d.data(), 'current_room': rooms[d.id]})).toList();
    l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  Future<SwapRequest> createRequest({required String currentHostel, required bool currentAc, required int currentSeater,
      String? room, required List<String> desiredHostels, bool? desiredAc, int? desiredSeater, String? reason, int days = 5}) async {
    final r = await _api('POST', '/v1/requests', body: {
      'current_hostel': currentHostel, 'current_ac': currentAc, 'current_seater': currentSeater, 'current_room': room,
      'desired_hostels': desiredHostels, 'desired_ac': desiredAc, 'desired_seater': desiredSeater, 'reason': reason,
      'expires_in_days': days});
    return SwapRequest.fromJson(Map<String, dynamic>.from(r));
  }

  Future<void> updateRequest(String id, {required List<String> desiredHostels, bool? desiredAc, int? desiredSeater,
          String? reason, String? room}) async =>
      _api('PATCH', '/v1/requests/$id', body: {'desired_hostels': desiredHostels, 'desired_ac': desiredAc,
        'desired_seater': desiredSeater, 'reason': reason, 'current_room': room});

  Future<void> cancelRequest(String id) async => _api('POST', '/v1/requests/$id/cancel');
  Future<void> deleteRequest(String id) async => _api('DELETE', '/v1/requests/$id');

  Future<List<MatchCandidate>> findMatches(String requestId) async {
    final rows = await _api('GET', '/v1/requests/$requestId/matches') as List;
    return rows.map((e) => MatchCandidate.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  // ---------------- Interests ----------------
  Future<void> expressInterest(String requestId, String offerId, String? message) async =>
      _api('POST', '/v1/requests/$requestId/interest', body: {'offer_request_id': offerId, 'message': message});
  Future<void> withdrawInterest(String id) async => _api('POST', '/v1/interests/$id/withdraw');
  Future<String?> respondInterest(String id, bool accept) async =>
      (await _api('POST', '/v1/interests/$id/respond', body: {'accept': accept}))['match_id'] as String?;

  Future<List<Interest>> _myInterests() async {
    final q = await _db.collection('interests').where('participants', arrayContains: uid).get();
    final l = q.docs.map((d) => Interest.fromJson(d.data())).toList();
    l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  Future<List<Interest>> incomingInterests() async => (await _myInterests()).where((i) => i.applicantId != uid).toList();
  Future<List<Interest>> outgoingInterests() async => (await _myInterests()).where((i) => i.applicantId == uid).toList();
  Future<Set<String>> appliedRequestIds() async =>
      (await outgoingInterests()).where((i) => i.status != 'withdrawn').map((i) => i.requestId).toSet();

  // ---------------- Matches ----------------
  Future<List<Match>> matches() async {
    final q = await _db.collection('matches').where('participants', arrayContains: uid).get();
    final l = q.docs.map((d) => Match.fromJson(d.data())).toList();
    l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  Future<Match?> matchById(String id) async {
    final d = await _db.collection('matches').doc(id).get();
    return d.exists ? Match.fromJson(d.data()!) : null;
  }

  Future<void> confirmMatch(String id) async => _api('POST', '/v1/matches/$id/confirm');
  Future<void> cancelMatch(String id) async => _api('POST', '/v1/matches/$id/cancel');
  Future<void> completeMatch(String id) async => _api('POST', '/v1/matches/$id/complete');
  Future<Partner?> partner(String matchId) async {
    final r = await _api('GET', '/v1/matches/$matchId/partner');
    return r == null ? null : Partner.fromJson(Map<String, dynamic>.from(r));
  }

  // ---------------- Chat (realtime) ----------------
  Stream<List<Conversation>> conversations() => _db.collection('conversations').where('participants', arrayContains: uid)
      .snapshots().map((s) {
        final l = s.docs.map((d) => Conversation.fromJson(d.data())).toList();
        l.sort((a, b) => (b.lastAt ?? DateTime(2000)).compareTo(a.lastAt ?? DateTime(2000)));
        return l;
      });

  Future<Conversation?> conversationForMatch(String matchId) async {
    final d = await _db.collection('conversations').doc(matchId).get();
    return d.exists ? Conversation.fromJson(d.data()!) : null;
  }

  Stream<List<Message>> messages(String conversationId) => _db.collection('conversations').doc(conversationId)
      .collection('messages').orderBy('created_at').limitToLast(300).snapshots()
      .map((s) => s.docs.map((d) => Message.fromJson(d.data())).toList());

  Future<void> sendMessage(String conversationId, String body) async =>
      _api('POST', '/v1/conversations/$conversationId/messages', body: {'body': body.trim()});
  Future<void> markRead(String conversationId) async => _api('POST', '/v1/conversations/$conversationId/read');

  // ---------------- Notifications (realtime) ----------------
  Stream<List<AppNotification>> notifications() => _db.collection('notifications').where('user_id', isEqualTo: uid)
      .snapshots().map((s) {
        final l = s.docs.map((d) => AppNotification.fromJson({...d.data(), 'id': d.id})).toList();
        l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return l.take(100).toList();
      });

  Future<void> markNotificationRead(String id) async =>
      _db.collection('notifications').doc(id).update({'read_at': FieldValue.serverTimestamp()});
  Future<void> markAllNotificationsRead() async {
    final q = await _db.collection('notifications').where('user_id', isEqualTo: uid).where('read_at', isNull: true).get();
    final b = _db.batch();
    for (final d in q.docs) {
      b.update(d.reference, {'read_at': FieldValue.serverTimestamp()});
    }
    await b.commit();
  }

  // ---------------- Knowledge base / support ----------------
  Future<List<PolicyArticle>> policies({String? query}) async {
    final q = await _db.collection('hostel_policies').get();
    var l = q.docs.map((d) => PolicyArticle.fromJson(d.data())).toList();
    final s = query?.trim().toLowerCase() ?? '';
    if (s.isNotEmpty) {
      l = l.where((a) => '${a.title} ${a.summary} ${a.topic}'.toLowerCase().contains(s)).toList();
    }
    l.sort((a, b) => a.topic == b.topic ? a.title.compareTo(b.title) : a.topic.compareTo(b.topic));
    return l;
  }

  Future<void> report({String? userId, String? requestId, required String reason}) async =>
      _db.collection('reports').add({'reporter_id': uid, 'reported_user': userId, 'request_id': requestId,
        'reason': reason, 'status': 'open', 'created_at': FieldValue.serverTimestamp()});

  // ---------------- Assistant ----------------
  Future<AssistantReply> ask(String question, List<Map<String, String>> history) async {
    try {
      final d = await _api('POST', '/v1/assistant/ask', body: {'question': question, 'history': history});
      return AssistantReply.fromJson(Map<String, dynamic>.from(d));
    } on AppException catch (e) {
      if (e.message.startsWith('Cannot reach')) {
        throw AppException('The hostel assistant server is unreachable right now. Please try again later.');
      }
      rethrow;
    }
  }
}
