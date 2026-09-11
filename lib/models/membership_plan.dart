class MembershipPlan {
  const MembershipPlan({
    required this.name,
    required this.price,
    required this.features,
    this.mostChosen = false,
    this.isCurrent = false,
  });

  final String name;
  final String price;
  final String features;
  final bool mostChosen;
  final bool isCurrent;
}
