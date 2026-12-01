import '../models/membership_plan.dart';

/// Mevcut üyelik planının garaj kotası aşıldığında.
class GarageLimitReachedException implements Exception {
  GarageLimitReachedException({
    required this.plan,
    required this.maxVehicles,
    required this.currentCount,
  });

  final MembershipPlan plan;
  final int maxVehicles;
  final int currentCount;

  String get messageTr =>
      '${plan.displayNameTr} planda en fazla $maxVehicles araç ekleyebilirsin. '
      '(Şu an: $currentCount)';

  @override
  String toString() => messageTr;
}
