import '../repositories/media_repository.dart';
import 'profile.dart';

/// The full response shape of `GET /api/public/mobile/profile?id=` (v3.1
/// mobile API guide, "Member profile (view one person)"):
/// `{ profile, media, shared_answers, is_me, connection, can_message,
///    blocked, contact_unlocked, phone_unlocked, phone_exchange }`.
///
/// This is deliberately a separate wrapper rather than new fields on
/// [Profile] — `profile` here is just the same profile row `Profile`
/// already models, but this endpoint nests it inside connection/
/// permission state ([connection], [canMessage], [blocked],
/// [contactUnlocked], [phoneUnlocked], [phoneExchange]) that a bare
/// profile row has no place for.
class MemberProfileDetail {
  MemberProfileDetail({
    required this.profile,
    required this.media,
    required this.sharedAnswers,
    required this.isMe,
    required this.connection,
    required this.canMessage,
    required this.blocked,
    required this.contactUnlocked,
    required this.phoneUnlocked,
    this.phoneExchange,
  });

  final Profile profile;

  /// Photos and intro video, already carrying ready-to-use URLs (per the
  /// guide) rather than storage-relative paths — `GalleryPhoto.fromMap`
  /// already handles either shape (`storage_path` or `url`), and
  /// `MemberAvatar` renders an `http`-prefixed value directly.
  final List<GalleryPhoto> media;

  final Map<String, dynamic> sharedAnswers;

  /// True when the viewed profile is the signed-in member's own.
  final bool isMe;

  /// One of `none`, `pending`, `accepted`.
  final String connection;

  final bool canMessage;

  final bool blocked;
  final bool contactUnlocked;
  final bool phoneUnlocked;

  /// Present once both members have agreed to swap numbers; otherwise
  /// `null`. Shape isn't pinned down further by the guide, so this is
  /// kept as a raw map for callers that need it.
  final Map<String, dynamic>? phoneExchange;

  bool get connectionPending => connection == 'pending';
  bool get connectionAccepted => connection == 'accepted';

  /// Every nested field below is read defensively by *type*, not just
  /// cast — a bare `as Map?`/`as List?` blew up with "type 'List
  /// <dynamic>' is not a subtype of type 'Map<dynamic, dynamic>'" the
  /// moment any of these came back as an empty `[]` instead of an empty
  /// `{}` (a common Postgres/PostgREST default for an aggregate with no
  /// rows — `shared_answers` and `phone_exchange` are the likeliest to
  /// do this when a member has neither). Checking `is Map`/`is List`
  /// first means an unexpected shape degrades to "empty/null" instead of
  /// crashing the whole profile screen.
  factory MemberProfileDetail.fromMap(Map<String, dynamic> map) {
    final profileRaw = map['profile'];
    final profileMap = profileRaw is Map ? profileRaw : const {};

    final mediaRaw = map['media'];
    final mediaList = mediaRaw is List ? mediaRaw : const [];

    final sharedAnswersRaw = map['shared_answers'];
    final sharedAnswers = sharedAnswersRaw is Map ? sharedAnswersRaw : null;

    final phoneExchangeRaw = map['phone_exchange'];
    final phoneExchange = phoneExchangeRaw is Map ? phoneExchangeRaw : null;

    return MemberProfileDetail(
      profile: Profile.fromMap(Map<String, dynamic>.from(profileMap)),
      media: mediaList
          .whereType<Map>()
          .map((m) => GalleryPhoto.fromMap(Map<String, dynamic>.from(m)))
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      sharedAnswers: sharedAnswers != null ? Map<String, dynamic>.from(sharedAnswers) : const {},
      isMe: map['is_me'] as bool? ?? false,
      connection: map['connection'] as String? ?? 'none',
      canMessage: map['can_message'] as bool? ?? false,
      blocked: map['blocked'] as bool? ?? false,
      contactUnlocked: map['contact_unlocked'] as bool? ?? false,
      phoneUnlocked: map['phone_unlocked'] as bool? ?? false,
      phoneExchange: phoneExchange != null ? Map<String, dynamic>.from(phoneExchange) : null,
    );
  }
}
