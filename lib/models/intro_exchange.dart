/// A warm intro request (v3.7 §3), as read from `warm_intro_requests`.
/// `admin_note` is the team's working note and is deliberately not
/// read.
class WarmIntroRequest {
  const WarmIntroRequest({
    required this.id,
    required this.status,
    this.note,
    this.priority = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;

  /// new · contacted · call_booked · introduced · declined · closed
  final String status;
  final String? note;
  final bool priority;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Closed and declined requests have ended; the member may ask again.
  bool get isOpen => status != 'closed' && status != 'declined';

  /// v3.7 §3.4 labels.
  String get label {
    switch (status) {
      case 'new':
        return 'Requested';
      case 'contacted':
        return 'In review';
      case 'call_booked':
        return 'Call booked';
      case 'introduced':
        return 'Introduced';
      case 'declined':
        return 'Not a fit';
      case 'closed':
        return 'Closed';
      default:
        return 'Requested';
    }
  }

  /// Progress step 1–4 (0 when ended).
  int get step {
    switch (status) {
      case 'new':
        return 1;
      case 'contacted':
        return 2;
      case 'call_booked':
        return 3;
      case 'introduced':
        return 4;
      default:
        return 0;
    }
  }

  factory WarmIntroRequest.fromMap(Map<String, dynamic> m) => WarmIntroRequest(
        id: (m['id'] ?? '').toString(),
        status: (m['status'] ?? 'new').toString(),
        note: m['note'] as String?,
        priority: m['priority'] == true,
        createdAt: m['created_at'] != null ? DateTime.tryParse(m['created_at'].toString()) : null,
        updatedAt: m['updated_at'] != null ? DateTime.tryParse(m['updated_at'].toString()) : null,
      );
}

/// A number exchange between two members (v3.7 §4.1,
/// `rpc('phone_exchange_for')`). Declined and withdrawn exchanges are
/// not returned at all.
class PhoneExchange {
  const PhoneExchange({
    required this.id,
    required this.status,
    this.requesterId,
    this.partnerId,
    this.myPhone,
    this.theirPhone,
    this.theirWhatsapp,
    this.respondedAt,
  });

  final String id;

  /// pending · accepted
  final String status;
  final String? requesterId;
  final String? partnerId;
  final String? myPhone;
  final String? theirPhone;
  final String? theirWhatsapp;
  final DateTime? respondedAt;

  bool get accepted => status == 'accepted';
  bool get pending => status == 'pending';

  bool askedBy(String? myProfileId) => myProfileId != null && requesterId == myProfileId;

  /// The chat shows the shared numbers for 48 hours after acceptance;
  /// afterwards they live on the member's profile only (v3.7 §4.4).
  bool get showInChat => !accepted || respondedAt == null || DateTime.now().difference(respondedAt!) < const Duration(hours: 48);

  static PhoneExchange? fromRpc(dynamic raw) {
    final row = raw is List ? (raw.isNotEmpty ? raw.first : null) : raw;
    if (row is! Map) return null;
    String? s(String k) {
      final v = row[k];
      return v == null || v.toString().trim().isEmpty ? null : v.toString();
    }

    return PhoneExchange(
      id: (row['id'] ?? '').toString(),
      status: (row['status'] ?? 'pending').toString(),
      requesterId: s('requester_id'),
      partnerId: s('partner_id'),
      myPhone: s('my_phone'),
      theirPhone: s('their_phone'),
      theirWhatsapp: s('their_whatsapp'),
      respondedAt: s('responded_at') != null ? DateTime.tryParse(s('responded_at')!) : null,
    );
  }
}

/// v3.7 §3.1(b): an active boost from `rpc('my_boosts')`.
class Boost {
  const Boost({required this.kind, this.expiresAt});
  final String kind;
  final DateTime? expiresAt;

  factory Boost.fromMap(Map<String, dynamic> m) => Boost(
        kind: (m['kind'] ?? '').toString(),
        expiresAt: m['expires_at'] != null ? DateTime.tryParse(m['expires_at'].toString()) : null,
      );
}
