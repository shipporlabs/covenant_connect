/// The Covenant Sound — mobile API v4.5 (`/sound`). Every list uses the
/// same [Sound] shape; nullable pieces are hidden rather than shown as
/// placeholders.

int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _date(Object? v) => _str(v) == null ? null : DateTime.tryParse(v.toString());

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

List<Sound> _sounds(Object? v) => _maps(v).map(Sound.fromMap).toList();

class SoundPlayback {
  const SoundPlayback({this.videoId, this.playlistId, this.embedUrl, this.watchUrl});
  final String? videoId;
  final String? playlistId;
  final String? embedUrl;
  final String? watchUrl;

  bool get playable => videoId != null || playlistId != null;

  factory SoundPlayback.fromMap(Map<String, dynamic> m) => SoundPlayback(
        videoId: _str(m['video_id']),
        playlistId: _str(m['playlist_id']),
        embedUrl: _str(m['embed_url']),
        watchUrl: _str(m['watch_url']),
      );
}

class SoundShare {
  const SoundShare({required this.url, this.appUrl, this.title, this.text});
  final String url;
  final String? appUrl;
  final String? title;
  final String? text;

  static SoundShare? fromMap(Object? raw) {
    final m = _map(raw);
    final url = _str(m['url']);
    if (url == null) return null;
    return SoundShare(url: url, appUrl: _str(m['app_url']), title: _str(m['title']), text: _str(m['text']));
  }

  /// What goes into the native share sheet.
  String get message => '${text ?? title ?? 'The Covenant Sound'}\n$url';
}

class Sound {
  const Sound({
    required this.id,
    required this.kind,
    required this.kindLabel,
    required this.title,
    this.description,
    this.categoryId,
    this.categoryName,
    this.durationLabel,
    this.durationClock,
    this.thumbnailUrl,
    this.featured = false,
    this.ctaLabel,
    this.playback = const SoundPlayback(),
    this.likes = 0,
    this.liked = false,
    this.saved = false,
    this.share,
  });

  final String id;
  final String kind;
  final String kindLabel;
  final String title;
  final String? description;
  final String? categoryId;
  final String? categoryName;
  final String? durationLabel;
  final String? durationClock;
  final String? thumbnailUrl;
  final bool featured;
  final String? ctaLabel;
  final SoundPlayback playback;
  final int likes;
  final bool liked;
  final bool saved;
  final SoundShare? share;

  /// "Video · 13 min · Courtship" without the missing pieces.
  String get meta => [kindLabel, durationLabel, categoryName].whereType<String>().join(' · ');

  Sound copyWith({bool? liked, int? likes, bool? saved}) => Sound(
        id: id,
        kind: kind,
        kindLabel: kindLabel,
        title: title,
        description: description,
        categoryId: categoryId,
        categoryName: categoryName,
        durationLabel: durationLabel,
        durationClock: durationClock,
        thumbnailUrl: thumbnailUrl,
        featured: featured,
        ctaLabel: ctaLabel,
        playback: playback,
        likes: likes ?? this.likes,
        liked: liked ?? this.liked,
        saved: saved ?? this.saved,
        share: share,
      );

  factory Sound.fromMap(Map<String, dynamic> m) {
    final cat = _map(m['category']);
    final kind = _str(m['kind']) ?? 'video';
    return Sound(
      id: m['id'].toString(),
      kind: kind,
      kindLabel: _str(m['kind_label']) ?? (kind[0].toUpperCase() + kind.substring(1)),
      title: _str(m['title']) ?? 'Untitled',
      description: _str(m['description']),
      categoryId: _str(cat['id']),
      categoryName: _str(cat['name']),
      durationLabel: _str(m['duration_label']),
      durationClock: _str(m['duration_clock']),
      thumbnailUrl: _str(m['thumbnail_url']),
      featured: m['featured'] == true,
      ctaLabel: _str(m['cta_label']),
      playback: SoundPlayback.fromMap(_map(m['playback'])),
      likes: _int(m['likes']) ?? 0,
      liked: m['liked'] == true,
      saved: m['saved'] == true,
      share: SoundShare.fromMap(m['share']),
    );
  }
}

class SoundCategory {
  const SoundCategory({required this.id, required this.name, this.icon, this.count});
  final String id;
  final String name;
  final String? icon;
  final int? count;

  factory SoundCategory.fromMap(Map<String, dynamic> m) =>
      SoundCategory(id: m['id'].toString(), name: _str(m['name']) ?? '', icon: _str(m['icon']), count: _int(m['count']));
}

class SoundLibraryPage {
  const SoundLibraryPage({
    this.featured,
    this.heading,
    this.empty,
    this.items = const [],
    this.total = 0,
    this.offset = 0,
    this.limit = 20,
    this.hasMore = false,
  });

  final Sound? featured;
  final String? heading;
  final String? empty;
  final List<Sound> items;
  final int total;
  final int offset;
  final int limit;
  final bool hasMore;

  factory SoundLibraryPage.fromMap(Map<String, dynamic> m) => SoundLibraryPage(
        featured: m['featured'] is Map ? Sound.fromMap(_map(m['featured'])) : null,
        heading: _str(m['heading']),
        empty: _str(m['empty']),
        items: _sounds(m['items']),
        total: _int(m['total']) ?? 0,
        offset: _int(m['offset']) ?? 0,
        limit: _int(m['limit']) ?? 20,
        hasMore: m['has_more'] == true,
      );
}

class SoundPack {
  const SoundPack({required this.id, required this.title, this.blurb, this.coverUrl, this.prompts = const [], this.emptyPrompt, this.sound});
  final String id;
  final String title;
  final String? blurb;
  final String? coverUrl;
  final List<String> prompts;
  final String? emptyPrompt;
  final Sound? sound;

  factory SoundPack.fromMap(Map<String, dynamic> m) => SoundPack(
        id: m['id'].toString(),
        title: _str(m['title']) ?? '',
        blurb: _str(m['blurb']),
        coverUrl: _str(m['cover_url']),
        prompts: m['prompts'] is List ? (m['prompts'] as List).map((e) => e.toString()).toList() : const [],
        emptyPrompt: _str(m['empty_prompt']),
        sound: m['sound'] is Map ? Sound.fromMap(_map(m['sound'])) : null,
      );
}

class ChallengeDay {
  const ChallengeDay({required this.dayNumber, required this.label, required this.title, this.note, this.sound, this.done = false, this.completedAt});
  final int dayNumber;
  final String label;
  final String title;
  final String? note;
  final Sound? sound;
  final bool done;
  final DateTime? completedAt;

  factory ChallengeDay.fromMap(Map<String, dynamic> m) {
    final n = _int(m['day_number']) ?? 0;
    return ChallengeDay(
      dayNumber: n,
      label: _str(m['label']) ?? 'Day $n',
      title: _str(m['title']) ?? '',
      note: _str(m['note']),
      sound: m['sound'] is Map ? Sound.fromMap(_map(m['sound'])) : null,
      done: m['done'] == true,
      completedAt: _date(m['completed_at']),
    );
  }
}

class SoundChallenge {
  const SoundChallenge({
    required this.id,
    required this.title,
    this.blurb,
    this.pointsPerDay = 0,
    this.totalDays = 0,
    this.doneDays = 0,
    this.progressLabel,
    this.badge,
    this.completed = false,
    this.pointsEarned = 0,
    this.nextDay,
    this.days = const [],
  });

  final String id;
  final String title;
  final String? blurb;
  final int pointsPerDay;
  final int totalDays;
  final int doneDays;
  final String? progressLabel;
  final String? badge;
  final bool completed;
  final int pointsEarned;
  final int? nextDay;
  final List<ChallengeDay> days;

  factory SoundChallenge.fromMap(Map<String, dynamic> m) => SoundChallenge(
        id: m['id'].toString(),
        title: _str(m['title']) ?? '',
        blurb: _str(m['blurb']),
        pointsPerDay: _int(m['points_per_day']) ?? 0,
        totalDays: _int(m['total_days']) ?? 0,
        doneDays: _int(m['done_days']) ?? 0,
        progressLabel: _str(m['progress_label']),
        badge: _str(m['badge']),
        completed: m['completed'] == true,
        pointsEarned: _int(m['points_earned']) ?? 0,
        nextDay: _int(m['next_day']),
        days: _maps(m['days']).map(ChallengeDay.fromMap).toList(),
      );
}

class SoundPlaylist {
  const SoundPlaylist({required this.id, required this.name, this.count = 0, this.sounds = const [], this.contains = false});
  final String id;
  final String name;
  final int count;
  final List<Sound> sounds;

  /// Only in the player's sheet: whether this sound is already in it.
  final bool contains;

  factory SoundPlaylist.fromMap(Map<String, dynamic> m) {
    final sounds = _sounds(m['sounds']);
    return SoundPlaylist(
      id: m['id'].toString(),
      name: _str(m['name']) ?? 'Playlist',
      count: _int(m['count']) ?? sounds.length,
      sounds: sounds,
      contains: m['contains'] == true,
    );
  }
}

class MySound {
  const MySound({this.saved = const [], this.liked = const [], this.playlists = const [], this.maxPlaylists = 50});
  final List<Sound> saved;
  final List<Sound> liked;
  final List<SoundPlaylist> playlists;
  final int maxPlaylists;

  factory MySound.fromMap(Map<String, dynamic> m) => MySound(
        saved: _sounds(m['saved']),
        liked: _sounds(m['liked']),
        playlists: _maps(m['playlists']).map(SoundPlaylist.fromMap).toList(),
        maxPlaylists: _int(m['max_playlists']) ?? 50,
      );
}

class SoundLimits {
  const SoundLimits({this.reflectionMin = 3, this.reflectionMax = 600, this.playlistNameMax = 60, this.maxPlaylists = 50});
  final int reflectionMin;
  final int reflectionMax;
  final int playlistNameMax;
  final int maxPlaylists;

  factory SoundLimits.fromMap(Map<String, dynamic> m) => SoundLimits(
        reflectionMin: _int(m['reflection_min']) ?? 3,
        reflectionMax: _int(m['reflection_max']) ?? 600,
        playlistNameMax: _int(m['playlist_name_max']) ?? 60,
        maxPlaylists: _int(m['max_playlists']) ?? 50,
      );
}

/// The website's wording, keyed as the server sends it.
class SoundCopy {
  const SoundCopy([this._m = const {}]);
  final Map<String, dynamic> _m;

  String call(String key, String fallback) => _str(_m[key]) ?? fallback;
}

/// `GET /sound` — every tab but My Sound.
class SoundHome {
  const SoundHome({
    this.tabs = const [],
    this.points = 0,
    this.pointsLabel,
    this.categories = const [],
    this.popular = const [],
    this.library = const SoundLibraryPage(),
    this.packs = const [],
    this.challenges = const [],
    this.limits = const SoundLimits(),
    this.copy = const SoundCopy(),
  });

  final List<({String id, String label})> tabs;

  /// Challenge points — their own tally, never the Points wallet (§8).
  final int points;
  final String? pointsLabel;
  final List<SoundCategory> categories;
  final List<Sound> popular;
  final SoundLibraryPage library;
  final List<SoundPack> packs;
  final List<SoundChallenge> challenges;
  final SoundLimits limits;
  final SoundCopy copy;

  factory SoundHome.fromMap(Map<String, dynamic> m) => SoundHome(
        tabs: _maps(m['tabs']).map((t) => (id: t['id'].toString(), label: _str(t['label']) ?? t['id'].toString())).toList(),
        points: _int(m['points']) ?? 0,
        pointsLabel: _str(m['points_label']),
        categories: _maps(m['categories']).map(SoundCategory.fromMap).toList(),
        popular: _sounds(m['popular']),
        library: SoundLibraryPage.fromMap(_map(m['library'])),
        packs: _maps(m['packs']).map(SoundPack.fromMap).toList(),
        challenges: _maps(m['challenges']).map(SoundChallenge.fromMap).toList(),
        limits: SoundLimits.fromMap(_map(m['limits'])),
        copy: SoundCopy(_map(m['copy'])),
      );
}

class Reflection {
  const Reflection({
    required this.id,
    required this.body,
    this.createdAt,
    this.mine = false,
    this.hiddenByTeam = false,
    this.authorName = 'Member',
    this.authorPhotoUrl,
    this.canDelete = false,
    this.canReport = false,
  });

  final String id;
  final String body;
  final DateTime? createdAt;
  final bool mine;
  final bool hiddenByTeam;
  final String authorName;
  final String? authorPhotoUrl;
  final bool canDelete;
  final bool canReport;

  String get initials {
    final parts = authorName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  factory Reflection.fromMap(Map<String, dynamic> m) {
    final a = _map(m['author']);
    return Reflection(
      id: m['id'].toString(),
      body: _str(m['body']) ?? '',
      createdAt: _date(m['created_at']),
      mine: m['mine'] == true,
      hiddenByTeam: m['hidden_by_team'] == true,
      authorName: _str(a['name']) ?? 'Member',
      authorPhotoUrl: _str(a['photo_url']),
      canDelete: m['can_delete'] == true,
      canReport: m['can_report'] == true,
    );
  }
}

/// `GET /sound?id=` — the player.
class SoundDetail {
  const SoundDetail({
    required this.sound,
    this.reflections = const [],
    this.reflectionTotal = 0,
    this.reflectionsHasMore = false,
    this.reflectionMin = 3,
    this.reflectionMax = 600,
    this.placeholder,
    this.emptyReflections,
    this.playlists = const [],
    this.moreLikeThis = const [],
  });

  final Sound sound;
  final List<Reflection> reflections;
  final int reflectionTotal;
  final bool reflectionsHasMore;
  final int reflectionMin;
  final int reflectionMax;
  final String? placeholder;
  final String? emptyReflections;
  final List<SoundPlaylist> playlists;
  final List<Sound> moreLikeThis;

  factory SoundDetail.fromMap(Map<String, dynamic> m) {
    final r = _map(m['reflections']);
    final rules = _map(m['reflection_rules']);
    return SoundDetail(
      sound: Sound.fromMap(_map(m['sound'])),
      reflections: _maps(r['items']).map(Reflection.fromMap).toList(),
      reflectionTotal: _int(r['total']) ?? 0,
      reflectionsHasMore: r['has_more'] == true,
      reflectionMin: _int(rules['min']) ?? 3,
      reflectionMax: _int(rules['max']) ?? 600,
      placeholder: _str(rules['placeholder']),
      emptyReflections: _str(rules['empty']),
      playlists: _maps(m['playlists']).map(SoundPlaylist.fromMap).toList(),
      moreLikeThis: _sounds(m['more_like_this']),
    );
  }
}

/// "12 Dec, 1:40 pm" in West Africa Time.
String soundWhen(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final w = d.toUtc().add(const Duration(hours: 1));
  final h = w.hour % 12 == 0 ? 12 : w.hour % 12;
  return '${w.day} ${months[w.month - 1]}, $h:${w.minute.toString().padLeft(2, '0')} ${w.hour < 12 ? 'am' : 'pm'}';
}
