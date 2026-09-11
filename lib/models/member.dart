class Member {
  const Member({
    required this.id,
    required this.name,
    required this.age,
    required this.city,
    required this.maritalStatus,
    this.verified = true,
    this.tags = const [],
    this.faithJourney,
    this.prayingFor,
    this.avatarSeed = 0,
  });

  final String id;
  final String name;
  final int age;
  final String city;
  final String maritalStatus;
  final bool verified;
  final List<String> tags;
  final String? faithJourney;
  final String? prayingFor;
  final int avatarSeed;
}
