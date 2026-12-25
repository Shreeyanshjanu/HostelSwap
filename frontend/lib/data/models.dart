DateTime _dt(dynamic v) => _dtn(v) ?? DateTime.now();
/// Accepts ISO strings (REST API) and Firestore Timestamps.
DateTime? _dtn(dynamic v) {
  if (v == null) return null;
  if (v is String) return DateTime.parse(v).toLocal();
  if (v is DateTime) return v.toLocal();
  return (v as dynamic).toDate().toLocal() as DateTime;
}

Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

class Hostel {
  final String code, name, gender;
  const Hostel(this.code, this.name, this.gender);
  factory Hostel.fromJson(Map<String, dynamic> j) => Hostel(j['code'], j['name'], j['gender']);
}

class Profile {
  final String id, fullName, email, phone, regNo, hostel, gender, verification;
  final DateTime createdAt;
  Profile({required this.id, required this.fullName, required this.email, required this.phone,
      required this.regNo, required this.hostel, required this.gender, required this.verification, required this.createdAt});
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
      id: j['id'], fullName: j['full_name'], email: j['email'] ?? '', phone: j['phone_number'],
      regNo: j['registration_number'], hostel: j['hostel_number'], gender: j['gender'],
      verification: j['verification_status'] ?? 'unverified', createdAt: _dt(j['created_at']));
  String get firstName => fullName.split(' ').first;
  bool get isVerified => verification == 'verified';
}

/// Request lifecycle shown to students.
enum ReqStatus { active, matched, confirmed, completed, cancelled, expired }

ReqStatus reqStatusFrom(String s) => ReqStatus.values.firstWhere((e) => e.name == s, orElse: () => ReqStatus.active);

class SwapRequest {
  final String id, ownerId, gender, currentHostel;
  final bool currentAc;
  final int currentSeater;
  final String? currentRoom, reason, ownerFirstName, ownerVerification;
  final List<String> desiredHostels;
  final bool? desiredAc;
  final int? desiredSeater;
  final ReqStatus status;
  final DateTime expiresAt, createdAt;
  final int interestCount;

  SwapRequest({required this.id, required this.ownerId, required this.gender, required this.currentHostel,
      required this.currentAc, required this.currentSeater, this.currentRoom, this.reason, this.ownerFirstName,
      this.ownerVerification, required this.desiredHostels, this.desiredAc, this.desiredSeater, required this.status,
      required this.expiresAt, required this.createdAt, this.interestCount = 0});

  factory SwapRequest.fromJson(Map<String, dynamic> j) => SwapRequest(
      id: j['id'], ownerId: j['owner_id'], gender: j['gender'], currentHostel: j['current_hostel'],
      currentAc: j['current_ac'], currentSeater: j['current_seater'], currentRoom: j['current_room'],
      reason: j['reason'], ownerFirstName: j['owner_first_name'], ownerVerification: j['owner_verification'],
      desiredHostels: List<String>.from(j['desired_hostels'] ?? const []), desiredAc: j['desired_ac'],
      desiredSeater: j['desired_seater'], status: reqStatusFrom(j['status'] ?? 'active'),
      expiresAt: _dt(j['expires_at']), createdAt: _dt(j['created_at']),
      interestCount: (j['interest_count'] as num?)?.toInt() ?? 0);

  bool get isExpired => status == ReqStatus.expired || (status == ReqStatus.active && expiresAt.isBefore(DateTime.now()));
  ReqStatus get effectiveStatus => isExpired ? ReqStatus.expired : status;
  String get currentLabel => '${currentAc ? 'AC' : 'Air-cooled'} · $currentSeater-seater';
  String get desiredLabel => [
        desiredAc == null ? 'AC or air-cooled' : (desiredAc! ? 'AC' : 'Air-cooled'),
        desiredSeater == null ? 'any seater' : '$desiredSeater-seater',
      ].join(' · ');
}

class MatchCandidate {
  final String requestId, currentHostel, ownerFirstName, ownerVerification;
  final bool currentAc;
  final int currentSeater, score;
  final List<String> desiredHostels;
  final DateTime expiresAt;
  MatchCandidate.fromJson(Map<String, dynamic> j)
      : requestId = j['request_id'], currentHostel = j['current_hostel'], ownerFirstName = j['owner_first_name'] ?? 'Student',
        ownerVerification = j['owner_verification'] ?? 'unverified', currentAc = j['current_ac'],
        currentSeater = j['current_seater'], score = j['score'], desiredHostels = List<String>.from(j['desired_hostels']),
        expiresAt = _dt(j['expires_at']);
}

class Interest {
  final String id, requestId, applicantId, offerRequestId, status;
  final String? message;
  final DateTime createdAt;
  final SwapRequest? request, offer; // joined
  Interest({required this.id, required this.requestId, required this.applicantId, required this.offerRequestId,
      required this.status, this.message, required this.createdAt, this.request, this.offer});
  factory Interest.fromJson(Map<String, dynamic> j) => Interest(
      id: j['id'], requestId: j['request_id'], applicantId: j['applicant_id'], offerRequestId: j['offer_request_id'],
      status: j['status'], message: j['message'], createdAt: _dt(j['created_at']),
      request: j['request'] is Map ? SwapRequest.fromJson(Map<String, dynamic>.from(j['request'])) : null,
      offer: j['offer'] is Map ? SwapRequest.fromJson(Map<String, dynamic>.from(j['offer'])) : null);
}

class Match {
  final String id, interestId, requestAId, requestBId, studentAId, studentBId, status;
  final DateTime? aConfirmedAt, bConfirmedAt;
  final int compatibility;
  final DateTime createdAt;
  final SwapRequest? requestA, requestB;
  Match.fromJson(Map<String, dynamic> j)
      : id = j['id'], interestId = j['interest_id'], requestAId = j['request_a_id'], requestBId = j['request_b_id'],
        studentAId = j['student_a_id'], studentBId = j['student_b_id'], status = j['status'],
        aConfirmedAt = _dtn(j['a_confirmed_at']), bConfirmedAt = _dtn(j['b_confirmed_at']),
        compatibility = j['compatibility'] ?? 0, createdAt = _dt(j['created_at']),
        requestA = j['request_a'] is Map ? SwapRequest.fromJson(_m(j['request_a'])) : null,
        requestB = j['request_b'] is Map ? SwapRequest.fromJson(_m(j['request_b'])) : null;
  SwapRequest? myCard(String uid) => uid == studentAId ? requestA : requestB;
  SwapRequest? partnerCard(String uid) => uid == studentAId ? requestB : requestA;
  bool confirmedBy(String uid) => uid == studentAId ? aConfirmedAt != null : bConfirmedAt != null;
  bool partnerConfirmed(String uid) => uid == studentAId ? bConfirmedAt != null : aConfirmedAt != null;
  String myRequest(String uid) => uid == studentAId ? requestAId : requestBId;
  String partnerRequest(String uid) => uid == studentAId ? requestBId : requestAId;
}

class Partner {
  final String fullName, hostel, verification;
  final String? phone, room;
  Partner.fromJson(Map<String, dynamic> j)
      : fullName = j['full_name'] ?? '', hostel = j['hostel_number'] ?? '', verification = j['verification'] ?? 'unverified',
        phone = j['phone_number'], room = j['room'];
}

class Conversation {
  final String id, matchId, studentAId, studentBId;
  final String? lastPreview;
  final DateTime? lastAt;
  final DateTime aRead, bRead;
  Conversation.fromJson(Map<String, dynamic> j)
      : id = j['id'], matchId = j['match_id'], studentAId = j['student_a_id'], studentBId = j['student_b_id'],
        lastPreview = j['last_message_preview'], lastAt = _dtn(j['last_message_at']),
        aRead = _dt(_m(j['read'])[j['student_a_id']] ?? j['a_last_read_at']), bRead = _dt(_m(j['read'])[j['student_b_id']] ?? j['b_last_read_at']);
  bool unreadFor(String uid) {
    if (lastAt == null) return false;
    final read = uid == studentAId ? aRead : bRead;
    return lastAt!.isAfter(read.add(const Duration(seconds: 1)));
  }
  String partnerId(String uid) => uid == studentAId ? studentBId : studentAId;
}

class Message {
  final String id, conversationId, senderId, body;
  final DateTime createdAt;
  final bool pending;
  Message({required this.id, required this.conversationId, required this.senderId, required this.body,
      required this.createdAt, this.pending = false});
  factory Message.fromJson(Map<String, dynamic> j) => Message(
      id: j['id'], conversationId: j['conversation_id'], senderId: j['sender_id'], body: j['body'], createdAt: _dt(j['created_at']));
}

class AppNotification {
  final String id, kind, title, body;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime createdAt;
  AppNotification.fromJson(Map<String, dynamic> j)
      : id = j['id'], kind = j['kind'], title = j['title'], body = j['body'],
        data = Map<String, dynamic>.from(j['data'] ?? {}), readAt = _dtn(j['read_at']), createdAt = _dt(j['created_at']);
  bool get unread => readAt == null;
}

class PolicyArticle {
  final String id, topic, title, summary, sourceTitle, sourceUrl;
  final int? page;
  final bool official;
  PolicyArticle.fromJson(Map<String, dynamic> j)
      : id = j['id'], topic = j['topic'], title = j['title'], summary = j['summary'], sourceTitle = j['source_title'],
        sourceUrl = j['source_url'], page = j['page'], official = j['is_official'] ?? true;
}

class Citation {
  final int n;
  final String title, url, snippet;
  final int? page;
  final bool official;
  Citation.fromJson(Map<String, dynamic> j)
      : n = j['n'], title = j['title'], url = j['url'], snippet = j['snippet'] ?? '', page = j['page'], official = j['official'] ?? false;
}

class AssistantReply {
  final String answer, status, disclaimer;
  final bool verified;
  final List<Citation> citations;
  AssistantReply.fromJson(Map<String, dynamic> j)
      : answer = j['answer'], status = j['status'], disclaimer = j['disclaimer'] ?? '', verified = j['verified'] ?? false,
        citations = (j['citations'] as List? ?? []).map((e) => Citation.fromJson(Map<String, dynamic>.from(e))).toList();
}
