import 'membership_plan.dart';

/// Firestore `users/{uid}` üzerindeki üyelik özeti.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.plan,
    this.phone,
    this.cityId,
    this.cityChangedAt,
    this.rewardPoints = 0,
    this.rewardBonusUntil,
    this.rewardBonusConsumed = true,
    this.offroadCredits = 0,
  });

  final String uid;
  final String email;
  final String displayName;
  final MembershipPlan plan;
  final String? phone;
  /// İl plaka kodu (örn. `20`) — etkinlik listesi bu alanla filtrelenir.
  final String? cityId;
  /// Kötü niyetli il değiştirip rota taramayı engellemek için son il değişim zamanı (30 gün koruma).
  final DateTime? cityChangedAt;
  final int rewardPoints;
  final DateTime? rewardBonusUntil;
  final bool rewardBonusConsumed;
  /// Grup etkinlik kayıtlarından kazanılan Offroad Kredisi (Faz 6).
  final int offroadCredits;

  bool get hasActiveRewardBonus {
    if (rewardBonusConsumed) return false;
    final until = rewardBonusUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  int? get effectiveMaxDownloadedCourses {
    final base = plan.maxDownloadedCourses;
    if (!hasActiveRewardBonus) return base;
    if (base == null) return null;
    return base + 1;
  }
}
