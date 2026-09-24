/// The response shape of `GET /api/public/mobile/checkout-status`
/// (v3 mobile API guide). Polled every 3 seconds for up to 60 seconds
/// after the Paystack webview closes — a `pending` latest row means
/// payment isn't confirmed yet; once it flips to `active`/`paid`,
/// refresh the profile and wallet.
class CheckoutStatus {
  const CheckoutStatus({
    this.membershipTier,
    this.membershipExpiresAt,
    this.latestMemberships = const [],
    this.latestPoints = const [],
    this.wallet,
  });

  final String? membershipTier;
  final String? membershipExpiresAt;
  final List<Map<String, dynamic>> latestMemberships;
  final List<Map<String, dynamic>> latestPoints;
  final Map<String, dynamic>? wallet;

  /// True once the most recent membership or Points purchase in this
  /// response has settled (anything other than `pending`) — the signal
  /// to stop polling and refresh the rest of the app's state.
  bool get isSettled {
    final latestMembershipStatus = latestMemberships.isNotEmpty ? latestMemberships.first['status']?.toString() : null;
    final latestPointsStatus = latestPoints.isNotEmpty ? latestPoints.first['status']?.toString() : null;
    if (latestMembershipStatus != null && latestMembershipStatus != 'pending') return true;
    if (latestPointsStatus != null && latestPointsStatus != 'pending') return true;
    return false;
  }

  factory CheckoutStatus.fromMap(Map<String, dynamic> map) => CheckoutStatus(
        membershipTier: map['membership_tier'] as String?,
        membershipExpiresAt: map['membership_expires_at'] as String?,
        latestMemberships: (map['latest_memberships'] as List?)?.cast<Map<String, dynamic>>() ?? const [],
        latestPoints: (map['latest_points'] as List?)?.cast<Map<String, dynamic>>() ?? const [],
        wallet: map['wallet'] is Map ? Map<String, dynamic>.from(map['wallet'] as Map) : null,
      );
}
