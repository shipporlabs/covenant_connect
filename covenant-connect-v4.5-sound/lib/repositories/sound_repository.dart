import '../models/sound.dart';
import '../services/public_api_client.dart';

/// The Covenant Sound — mobile API v4.5 (`/sound`, `/share`).
class SoundRepository {
  SoundRepository({PublicApiClient? apiClient}) : _api = apiClient ?? PublicApiClient();

  final PublicApiClient _api;
  static const _path = '/api/public/mobile/sound';

  /// §2 — the whole screen (every tab but My Sound).
  Future<SoundHome> home() async => SoundHome.fromMap(await _get());

  /// §3 — search, category and paging. Returns categories too.
  Future<SoundLibraryPage> library({String? q, String? categoryId, String? kind, int offset = 0, int limit = 20}) async {
    final res = await _get({
      'view': 'library',
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (categoryId != null) 'category': categoryId,
      if (kind != null) 'kind': kind,
      'offset': '$offset',
      'limit': '$limit',
    });
    return SoundLibraryPage.fromMap(res['library'] is Map ? Map<String, dynamic>.from(res['library'] as Map) : const {});
  }

  /// §5 — My Sound.
  Future<MySound> mine() async {
    final res = await _get({'view': 'mine'});
    return MySound.fromMap(res['mine'] is Map ? Map<String, dynamic>.from(res['mine'] as Map) : const {});
  }

  /// §7 / §8 — one tab at a time (pull-to-refresh on those tabs).
  Future<List<SoundPack>> packs() async {
    final res = await _get({'view': 'packs'});
    return SoundHome.fromMap({'packs': res['packs']}).packs;
  }

  Future<({int points, List<SoundChallenge> challenges})> challenges() async {
    final res = await _get({'view': 'challenges'});
    final h = SoundHome.fromMap(res);
    return (points: h.points, challenges: h.challenges);
  }

  /// §4 — the player.
  Future<SoundDetail> sound(String id) async => SoundDetail.fromMap(await _get({'id': id}));

  /// More reflections (newest first).
  Future<SoundDetail> moreReflections(String id, int offset) async =>
      SoundDetail.fromMap(await _get({'id': id, 'offset': '$offset'}));

  // ------------------------------------------------------------- actions

  Future<({bool liked, int likes})> like(String soundId, bool on) async {
    final r = await _post({'action': 'like', 'sound_id': soundId, 'on': on});
    return (liked: r['liked'] == true, likes: (r['likes'] as num?)?.toInt() ?? 0);
  }

  Future<({bool saved, String? message})> save(String soundId, bool on) async {
    final r = await _post({'action': 'save', 'sound_id': soundId, 'on': on});
    return (saved: r['saved'] == true, message: r['message']?.toString());
  }

  Future<Reflection> reflect(String soundId, String body) async {
    final r = await _post({'action': 'reflect', 'sound_id': soundId, 'body': body});
    return Reflection.fromMap(Map<String, dynamic>.from(r['reflection'] as Map));
  }

  Future<void> deleteReflection(String id) => _post({'action': 'delete_reflection', 'reflection_id': id});

  /// Returns the thank-you to show.
  Future<String> reportReflection(String id, {String? reason}) async {
    final r = await _post({'action': 'report_reflection', 'reflection_id': id, if (reason != null && reason.isNotEmpty) 'reason': reason});
    return r['message']?.toString() ?? 'Thank you. Our team will take a look.';
  }

  Future<SoundPlaylist> createPlaylist(String name) => _playlist({'action': 'create_playlist', 'name': name});

  Future<SoundPlaylist> renamePlaylist(String id, String name) =>
      _playlist({'action': 'rename_playlist', 'playlist_id': id, 'name': name});

  Future<void> deletePlaylist(String id) => _post({'action': 'delete_playlist', 'playlist_id': id});

  Future<SoundPlaylist> addToPlaylist(String playlistId, String soundId) =>
      _playlist({'action': 'playlist_add', 'playlist_id': playlistId, 'sound_id': soundId});

  Future<SoundPlaylist> removeFromPlaylist(String playlistId, String soundId) =>
      _playlist({'action': 'playlist_remove', 'playlist_id': playlistId, 'sound_id': soundId});

  Future<SoundPlaylist> move(String playlistId, String soundId, {required bool up}) =>
      _playlist({'action': 'playlist_move', 'playlist_id': playlistId, 'sound_id': soundId, 'direction': up ? 'up' : 'down'});

  /// §8 — tick / un-tick a challenge day.
  Future<({int points, SoundChallenge challenge, String? message})> setDay(String challengeId, int day, {required bool done}) async {
    final r = await _post({'action': done ? 'complete_day' : 'undo_day', 'challenge_id': challengeId, 'day_number': day});
    return (
      points: (r['points'] as num?)?.toInt() ?? 0,
      challenge: SoundChallenge.fromMap(Map<String, dynamic>.from(r['challenge'] as Map)),
      message: r['message']?.toString(),
    );
  }

  /// §9 — share fields from only an id.
  Future<SoundShare?> share(String soundId) async {
    try {
      return SoundShare.fromMap(await _api.get('/api/public/mobile/share', query: {'type': 'sound', 'id': soundId}));
    } catch (e) {
      throw SoundException.from(e);
    }
  }

  Future<SoundPlaylist> _playlist(Map<String, dynamic> body) async {
    final r = await _post(body);
    return SoundPlaylist.fromMap(Map<String, dynamic>.from(r['playlist'] as Map));
  }

  Future<Map<String, dynamic>> _get([Map<String, String>? query]) async {
    try {
      return await _api.get(_path, query: query);
    } catch (e) {
      throw SoundException.from(e);
    }
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> body) async {
    try {
      return await _api.post(_path, body);
    } catch (e) {
      throw SoundException.from(e);
    }
  }
}

/// §10 refusals; [message] is the server's sentence.
class SoundException implements Exception {
  SoundException(this.code, this.message);
  final String code;
  final String message;

  factory SoundException.from(Object e) {
    if (e is SoundException) return e;
    if (e is PublicEndpointNotExposedException) {
      return e.serverError != null
          ? SoundException('not_found', e.serverError!)
          : SoundException('not_available', 'The Covenant Sound is not available yet. Please try again later.');
    }
    if (e is PublicApiException) {
      final code = e.code ?? (e.statusCode == 401 ? 'unauthorized' : (e.errorCode ?? 'failed'));
      return SoundException(code, code == 'unauthorized' ? 'Please sign in again.' : (e.message ?? 'Something went wrong. Please try again.'));
    }
    return SoundException('failed', "Couldn't reach the server. Check your connection and try again.");
  }

  @override
  String toString() => message;
}
