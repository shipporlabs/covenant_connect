class CommunityEvent {
  const CommunityEvent({
    required this.id,
    required this.title,
    required this.dateLabel,
    required this.location,
    this.rsvped = false,
    this.spacesLeft,
    this.avatarSeed = 0,
  });

  final String id;
  final String title;
  final String dateLabel;
  final String location;
  final bool rsvped;
  final int? spacesLeft;
  final int avatarSeed;
}
