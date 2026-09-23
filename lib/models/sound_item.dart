/// UI-facing sound item, adapted from the real `sound_content` table
/// (v2 guide §13 "The Covenant Sound"). Real columns: `id`,
/// `category_id` (FK to `sound_categories`), `kind`
/// (`video`/`audio`/`podcast`/`playlist`), `title`, `description`,
/// `youtube_url`, `youtube_id`, `playlist_id`, `thumbnail_url`,
/// `custom_thumbnail_path`, `duration_seconds`, `featured`, `status`
/// (`draft`/`published`/`archived`), `sort_order`. Every track here is a
/// YouTube video/playlist, not a self-hosted audio file — corrected from
/// an earlier guess at a `duration_label`/`thumbnail_path` shape with no
/// YouTube linkage at all.
class SoundItem {
  const SoundItem({
    required this.id,
    required this.title,
    required this.category,
    required this.duration,
    this.avatarSeed = 0,
    this.thumbnailStoragePath,
    this.thumbnailUrl,
    this.youtubeUrl,
    this.youtubeId,
    this.kind = 'video',
    this.description,
    this.featured = false,
    this.audioUrl,
    this.liked = false,
    this.saved = false,
  });

  final String id;
  final String title;

  /// Display label for the track's `sound_categories` row (name), or
  /// `kind` when no category resolved.
  final String category;

  /// Formatted from `duration_seconds` (e.g. "8:00").
  final String duration;
  final int avatarSeed;

  /// Path inside the `sound-thumbnails` bucket (`custom_thumbnail_path`),
  /// if the team uploaded a custom cover.
  final String? thumbnailStoragePath;

  /// `thumbnail_url` — YouTube's own thumbnail, used when no custom one
  /// is set (this is the common case per the example rows).
  final String? thumbnailUrl;
  final String? youtubeUrl;
  final String? youtubeId;

  /// `video`, `audio`, `podcast` or `playlist`.
  final String kind;
  final String? description;
  final bool featured;

  /// Deprecated alias kept for the (currently UI-only) player — resolves
  /// to [youtubeUrl] now that content is YouTube-hosted rather than a
  /// signed storage URL.
  final String? audioUrl;
  final bool liked;
  final bool saved;
}
