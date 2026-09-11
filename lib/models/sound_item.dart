class SoundItem {
  const SoundItem({
    required this.id,
    required this.title,
    required this.category,
    required this.duration,
    this.avatarSeed = 0,
  });

  final String id;
  final String title;
  final String category;
  final String duration;
  final int avatarSeed;
}
