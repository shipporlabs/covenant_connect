/// UI-facing sound item. `category` is a display label derived from
/// whichever content type row this came from (`sound_content` vs
/// `sound_packs`) — see SoundRepository.
class SoundItem {
  const SoundItem({
    required this.id,
    required this.title,
    required this.category,
    required this.duration,
    this.avatarSeed = 0,
    this.thumbnailStoragePath,
    this.audioUrl,
    this.liked = false,
    this.saved = false,
  });

  final String id;
  final String title;
  final String category;
  final String duration;
  final int avatarSeed;

  /// Path inside the `sound-thumbnails` bucket.
  final String? thumbnailStoragePath;

  /// Wherever `sound_content` stores the playable file — assumed to be a
  /// signed-URL-able storage path already resolved by the repository, or
  /// a direct URL if the backend serves audio differently. Verify against
  /// `src/integrations/supabase/types.ts`.
  final String? audioUrl;
  final bool liked;
  final bool saved;
}
