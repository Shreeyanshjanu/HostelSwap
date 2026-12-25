class V {
  static String? name(String? v) {
    final s = v?.trim() ?? '';
    if (s.length < 2) return 'Enter your full name';
    if (s.length > 80) return 'Name is too long';
    if (!RegExp(r"^[A-Za-z][A-Za-z .'-]+$").hasMatch(s)) return 'Use letters only';
    return null;
  }

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your email';
    if (!RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(s)) return 'Enter a valid email address';
    return null;
  }

  /// Indian mobile: 10 digits starting 6-9, optional +91.
  static String? phone(String? v) {
    final s = normalizePhone(v ?? '');
    if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(s)) return 'Enter a valid 10-digit Indian mobile number';
    return null;
  }

  static String normalizePhone(String v) {
    var d = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    return '+91$d';
  }

  /// LPU registration numbers are 8 digits.
  static String? regNo(String? v) {
    final s = v?.trim() ?? '';
    if (!RegExp(r'^\d{8}$').hasMatch(s)) return 'Registration number must be 8 digits';
    return null;
  }

  static String? password(String? v) {
    final s = v ?? '';
    if (s.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) return 'Use letters and at least one number';
    return null;
  }

  static String? required(String? v, [String label = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$label is required' : null;
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return '${t.day} ${_months[t.month - 1]}';
}

String expiresIn(DateTime t) {
  final d = t.difference(DateTime.now());
  if (d.isNegative) return 'Expired';
  if (d.inHours < 1) return 'Expires in ${d.inMinutes}m';
  if (d.inHours < 24) return 'Expires in ${d.inHours}h';
  return 'Expires in ${d.inDays}d ${d.inHours % 24}h';
}

String clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

String dateLabel(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
