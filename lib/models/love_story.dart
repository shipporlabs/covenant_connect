/// A single testimonial from the real `love_stories` table (v2 guide
/// §13 "Community" section). Real columns: `id`, `title`, `body`,
/// `quote`, `couple`, `detail`, `likes`, `submitted_by`, `status`
/// (default `'published'`), `moderation_note`, `reviewed_at`,
/// `reviewed_by`, `media_url`, `media_kind` (`photo`/`video`),
/// `media_path`, `media_caption`. This replaces an earlier guess at
/// `couple_names`/`status_label`/`cover_path`/`featured` columns, none
/// of which exist — there's also no `featured` flag, so the screen
/// picks a "featured" story client-side (most-liked) instead of reading
/// one.
class LoveStory {
  const LoveStory({
    required this.id,
    required this.couple,
    this.title,
    this.detail,
    this.quote,
    this.body,
    this.likes = 0,
    this.mediaUrl,
    this.mediaPath,
    this.mediaKind,
    this.mediaCaption,
  });

  final String id;

  /// e.g. "Ada & Tunde".
  final String couple;
  final String? title;

  /// e.g. "10 months courtship, married 1 year".
  final String? detail;
  final String? quote;
  final String? body;
  final int likes;
  final String? mediaUrl;
  final String? mediaPath;
  final String? mediaKind;
  final String? mediaCaption;

  factory LoveStory.fromMap(Map<String, dynamic> map) => LoveStory(
        id: map['id'].toString(),
        couple: (map['couple'] ?? 'A Covenant Connect couple').toString(),
        title: map['title'] as String?,
        detail: map['detail'] as String?,
        quote: map['quote'] as String?,
        body: map['body'] as String?,
        likes: map['likes'] as int? ?? 0,
        mediaUrl: map['media_url'] as String?,
        mediaPath: map['media_path'] as String?,
        mediaKind: map['media_kind'] as String?,
        mediaCaption: map['media_caption'] as String?,
      );
}
