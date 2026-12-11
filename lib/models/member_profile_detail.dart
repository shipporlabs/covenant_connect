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
    this.sharedPhone,
    this.percent,
    this.sharedList = const [],
  });

  final Profile profile;

  /// Photos and intro video, already carrying ready-to-use URLs (per the
  /// guide) rather than storage-relative paths — `GalleryPhoto.fromMap`
  /// already handles either shape (`storage_path` or `url`), and
  /// `MemberAvatar` renders an `http`-prefixed value directly.
  final List<GalleryPhoto> media;

  final Map<String, dynamic> sharedAnswers;

  /// v3.6: `shared_answers` is a list of short labels for the "You both
  /// share" chips (show up to 8). When an older server sends a map, its
  /// values are flattened into this list.
  final List<String> sharedList;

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

  /// v3.4: the other member's number, present only after both members
  /// agreed to share numbers. Accepts a plain string or an object with a
  /// `phone`/`number`/`whatsapp` key, since the guide doesn't pin the
  /// shape down.
  final String? sharedPhone;

  /// Match percentage if the endpoint includes one (top-level `percent`
  /// or `shared_answers.percent`). The Matches tab also passes the
  /// card's percent when opening a profile, which wins over this.
  final int? percent;

  /// Values the two members share for one profile field, lower-cased,
  /// read from [sharedAnswers] (v3.4: "for 'Why you match' /
  /// highlighting shared chips"). The guide doesn't fix the shape, so a
  /// list, a single string, or `{values: [...]}` are all accepted.
  Set<String> sharedValuesFor(String key) {
    final raw = sharedAnswers[key];
    Iterable<dynamic> items;
    if (raw is List) {
      items = raw;
    } else if (raw is Map && raw['values'] is List) {
      items = raw['values'] as List;
    } else if (raw is String || raw is num) {
      items = [raw];
    } else {
      items = const [];
    }
    return items.map((e) => e.toString().trim().toLowerCase()).where((e) => e.isNotEmpty).toSet();
  }

  /// "Why you match" lines built from [sharedAnswers]: one
  /// `(label, value)` per shared field, skipping bookkeeping keys.
  List<(String, String)> get whyYouMatch {
    const skip = {'percent', 'children', 'count', 'total'};
    final out = <(String, String)>[];
    sharedAnswers.forEach((key, value) {
      if (skip.contains(key)) return;
      String text;
      if (value is List) {
        text = value.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).join(', ');
      } else if (value is Map && value['values'] is List) {
        text = (value['values'] as List).map((e) => e.toString()).join(', ');
      } else if (value is bool) {
        text = value ? 'Yes' : '';
      } else {
        text = value?.toString() ?? '';
      }
      if (text.trim().isEmpty) return;
      final label = key == 'core_values' ? 'Values' : key.replaceAll('_', ' ');
      out.add((label[0].toUpperCase() + label.substring(1), text));
    });
    return out;
  }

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
    final sharedList = <String>[];
    if (sharedAnswersRaw is List) {
      for (final e in sharedAnswersRaw) {
        final t = (e is Map ? (e['text'] ?? e['label'] ?? '') : e).toString().trim();
        if (t.isNotEmpty) sharedList.add(t);
      }
    } else if (sharedAnswers != null) {
      sharedAnswers.forEach((k, v) {
        if (k == 'percent' || k == 'children') return;
        if (v is List) {
          sharedList.addAll(v.map((e) => e.toString()).where((e) => e.trim().isNotEmpty));
        } else if (v is String && v.trim().isNotEmpty) {
          sharedList.add(v.trim());
        }
      });
    }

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
      sharedPhone: _readPhone(map['shared_phone']) ?? _readPhone(profileMap['shared_phone']),
      sharedList: sharedList,
      percent: (map['percent'] as num?)?.round() ??
          (sharedAnswers != null ? (sharedAnswers['percent'] as num?)?.round() : null),
    );
  }

  static String? _readPhone(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) return raw.trim().isEmpty ? null : raw.trim();
    if (raw is Map) {
      for (final key in ['phone', 'number', 'whatsapp']) {
        final v = raw[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
    }
    return null;
  }
}
