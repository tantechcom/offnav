/// Üyelik paketleri. Firestore `users/{uid}.plan` alanı bu stringlerle eşleşir.
enum MembershipPlan {
  /// Ücretsiz — garajda 1 araç; haritada en fazla 1 indirilen parkur, Parkurlarım’da en
  /// fazla 5 kişisel kayıt (GPS rota dahil); indirileni “kendi parkurum”a taşıyamaz.
  amateur,

  /// Ücretli — garajda 3 araç; en fazla 5 indirilen parkur (her biri için ayrı çevre
  /// paketi); bunlardan en fazla 3’ünü Parkurlarım’a ekleyebilir.
  usta,

  /// Ücretsiz, yalnızca yönetici atar — garaj ve harita/parkur kotası şimdilik sınırsız.
  professional,
}

extension MembershipPlanFields on MembershipPlan {
  /// Firestore'da saklanan değer.
  String get firestoreValue => switch (this) {
        MembershipPlan.amateur => 'amateur',
        MembershipPlan.usta => 'usta',
        MembershipPlan.professional => 'professional',
      };

  String get displayNameTr => switch (this) {
        MembershipPlan.amateur => 'Amatör',
        MembershipPlan.usta => 'Usta',
        MembershipPlan.professional => 'Profesyonel',
      };

  /// `null` = kotasız (sınırsız).
  int? get maxGarageVehicles => switch (this) {
        MembershipPlan.amateur => 1,
        MembershipPlan.usta => 3,
        MembershipPlan.professional => null,
      };

  // —— Harita / parkur (İndirilen parkurlar vs Parkurlarım) ——

  /// Aynı anda tutulabilecek **indirilen parkur** (her biri + çevre coğrafyası) üst sınırı.
  /// `null` = sınırsız (Profesyonel).
  int? get maxDownloadedCourses => switch (this) {
        MembershipPlan.amateur => 1,
        MembershipPlan.usta => 5,
        MembershipPlan.professional => null,
      };

  /// **Parkurlarım** listesindeki kişisel kayıt üst sınırı (GPS rota dahil). İndirilenler bu sayılmaz.
  /// `null` = sınırsız (Profesyonel).
  int? get maxSavedMyCourses => switch (this) {
        MembershipPlan.amateur => 5,
        MembershipPlan.usta => 3,
        MembershipPlan.professional => null,
      };

  /// İndirilen parkurdan **Parkurlarım**’a “kendi parkurum olarak kaydet” akışı.
  /// Amatör: kapalı; Usta ve Profesyonel: açık (üst sınırlar yukarıdaki getter’larla).
  bool get canPromoteDownloadedCourseToMyCourses => switch (this) {
        MembershipPlan.amateur => false,
        MembershipPlan.usta => true,
        MembershipPlan.professional => true,
      };

  /// Genel etkinlik oluşturma (Firestore kuralları ile de doğrulanır).
  bool get canCreatePublicEvents => this == MembershipPlan.professional;

  /// Parkur çevresinde offline indirilecek coğrafya için tampon yarıçapı (metre).
  /// Ölçü netleşince burada veya plan bazlı `switch` ile atanır; şimdilik [null].
  double? get courseOfflineBufferRadiusMeters => null;

  String get shortDescriptionTr => switch (this) {
        MembershipPlan.amateur =>
          'Ücretsiz — garajda en fazla 1 araç.',
        MembershipPlan.usta =>
          'Ücretli — garajda en fazla 3 araç.',
        MembershipPlan.professional =>
          'Yönetici ataması — genişletilmiş haklar (detaylar adım adım eklenecek).',
      };
}

MembershipPlan membershipPlanFromFirestore(String? raw) {
  switch (raw) {
    case 'usta':
      return MembershipPlan.usta;
    case 'professional':
      return MembershipPlan.professional;
    case 'amateur':
    default:
      return MembershipPlan.amateur;
  }
}
