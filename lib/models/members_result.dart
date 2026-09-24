import 'profile.dart';

/// The response of `GET /api/public/mobile/members` (v3 mobile API
/// guide) — a paginated, filterable "browse everyone" list. Each row in
/// `members` is a full profile object (the guide literally shows
/// `"members":[ {…profile…} ]`), so this reuses [Profile.fromMap]
/// directly rather than a separate shape. This replaces the earlier
/// `BrowseScreen`, which had no "browse everyone" endpoint to call and
/// showed the day's Spotlight deck instead — that limitation is gone.
class MembersResult {
  const MembersResult({
    required this.tier,
    this.allowedFilters = const [],
    this.ignoredFilters = const [],
    required this.page,
    required this.pageSize,
    required this.total,
    this.members = const [],
  });

  final String tier;

  /// Filter param names this member's plan can use.
  final List<String> allowedFilters;

  /// Filter param names sent in the request but dropped server-side
  /// because the plan doesn't include them — show a lock icon on those
  /// filter controls rather than silently ignoring the member's choice.
  final List<String> ignoredFilters;
  final int page;
  final int pageSize;
  final int total;
  final List<Profile> members;

  bool get hasNextPage => page * pageSize < total;

  factory MembersResult.fromMap(Map<String, dynamic> map) => MembersResult(
        tier: (map['tier'] ?? 'seeker').toString(),
        allowedFilters: (map['allowed_filters'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        ignoredFilters: (map['ignored_filters'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        page: map['page'] as int? ?? 1,
        pageSize: map['page_size'] as int? ?? 20,
        total: map['total'] as int? ?? 0,
        members: (map['members'] as List?)?.map((e) => Profile.fromMap(Map<String, dynamic>.from(e as Map))).toList() ?? const [],
      );
}
