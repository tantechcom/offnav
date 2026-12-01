import '../models/membership_plan.dart';

class DownloadLimitReachedException implements Exception {
  DownloadLimitReachedException(this.plan, this.maxAllowed, this.currentCount);

  final MembershipPlan plan;
  final int maxAllowed;
  final int currentCount;

  String get messageTr =>
      '${plan.displayNameTr} planda en fazla $maxAllowed parkur indirebilirsin. '
      '(Şu an: $currentCount)';

  @override
  String toString() => messageTr;
}

class DuplicateDownloadException implements Exception {
  const DuplicateDownloadException();

  String get messageTr => 'Bu parkur zaten indirilenler listende.';

  @override
  String toString() => messageTr;
}

class PromotionNotAllowedException implements Exception {
  const PromotionNotAllowedException();

  String get messageTr =>
      'Bu planda indirilen parkuru Parkurlarım’a taşıyamazsın.';

  @override
  String toString() => messageTr;
}

class MyCourseLimitReachedException implements Exception {
  MyCourseLimitReachedException({
    required this.plan,
    required this.maxAllowed,
    required this.currentCount,
  });

  final MembershipPlan plan;
  final int maxAllowed;
  final int currentCount;

  String get messageTr =>
      '${plan.displayNameTr} planda Parkurlarım’da en fazla $maxAllowed kayıt olabilir. '
      '(Şu an: $currentCount)';

  @override
  String toString() => messageTr;
}

class CourseAlreadyInMyListException implements Exception {
  const CourseAlreadyInMyListException();

  String get messageTr => 'Bu parkur zaten Parkurlarım listende.';

  @override
  String toString() => messageTr;
}
