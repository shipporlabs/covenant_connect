/// A single testimonial from the guide's `love_stories` table (§2/§4
/// list it among the community & content tables alongside
/// `community_events` and `sound_content`, but doesn't give its column
/// shape). Column names assumed below — verify against
/// `src/integrations/supabase/types.ts` and adjust `fromMap` only;
/// nothing outside this file depends on the raw column names.
class LoveStory {
  const LoveStory({
    required this.id,
    required this.coupleNames,
    required this.statusLabel,
    this.location,
    this.quote,
    this.body,
    this.coverStoragePath,
    this.featured = false,
  });

  final String id;

  /// e.g. "Ada & Tunde".
  final String coupleNames;

  /// e.g. "married March 2026", "engaged after 6 months", "courting".
  final String statusLabel;
  final String? location;
  final String? quote;
  final String? body;
  final String? coverStoragePath;
  final bool featured;

  factory LoveStory.fromMap(Map<String, dynamic> map) => LoveStory(
        id: map['id'].toString(),
        coupleNames: (map['couple_names'] ?? map['names'] ?? 'A Covenant Connect couple').toString(),
        statusLabel: (map['status_label'] ?? map['status'] ?? '').toString(),
        location: map['location'] as String?,
        quote: map['quote'] as String?,
        body: (map['body'] ?? map['description']) as String?,
        coverStoragePath: map['cover_path'] as String?,
        featured: map['featured'] as bool? ?? false,
      );
}
