import 'package:flutter/material.dart';

import '../../data/course_library_exception.dart';
import '../../data/course_repository.dart';
import '../../data/user_course_repository.dart';
import '../../models/course_summary.dart';
import '../../models/membership_plan.dart';
import '../../models/user_downloaded_course.dart';
import '../../models/user_profile.dart';
import '../../theme/app_theme.dart';

void showMapCatalogSheet(BuildContext context, {UserProfile? profile}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.card,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => _MapCatalogSheetBody(profile: profile),
  );
}

class _MapCatalogSheetBody extends StatelessWidget {
  const _MapCatalogSheetBody({required this.profile});

  final UserProfile? profile;

  static void _snack(BuildContext context, String msg, {bool err = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: err ? Colors.red.shade800 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final courseRepo = CourseRepository();
    final userCourseRepo = UserCourseRepository();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return StreamBuilder<List<UserDownloadedCourse>>(
          stream: userCourseRepo.watchDownloaded(),
          builder: (context, downSnap) {
            final downloaded = downSnap.data ?? const <UserDownloadedCourse>[];
            final downCount = downloaded.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Parkur kataloğu',
                          style: TextStyle(
                            color: AppColors.onDark,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon:
                            const Icon(Icons.close, color: AppColors.label),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    profile == null
                        ? 'Profil yükleniyor…'
                        : _catalogHint(profile!.plan, downCount),
                    style: const TextStyle(
                      color: AppColors.label,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: StreamBuilder<List<CourseSummary>>(
                    stream: courseRepo.watchCatalog(),
                    builder: (context, catSnap) {
                      if (catSnap.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Liste yüklenemedi: ${catSnap.error}',
                              style: const TextStyle(color: AppColors.label),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      final list = catSnap.data;
                      if (list == null) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                          ),
                        );
                      }
                      if (list.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Henüz katalogda parkur yok. Firebase’de `courses` '
                              'koleksiyonuna doküman ekleyin.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.label),
                            ),
                          ),
                        );
                      }

                      final plan = profile?.plan ?? MembershipPlan.amateur;
                      final maxD = profile?.effectiveMaxDownloadedCourses ??
                          plan.maxDownloadedCourses;
                      final atCap = maxD != null && downCount >= maxD;

                      return ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final c = list[i];
                          final already = downloaded
                              .any((d) => d.catalogCourseId == c.id);
                          final canAdd = !already && !atCap && profile != null;

                          return Card(
                            color: AppColors.chipIdle,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        c.name,
                                        style: const TextStyle(
                                          color: AppColors.onDark,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: c.description
                                                  ?.isNotEmpty ==
                                              true ||
                                          c.hasPolyline
                                          ? Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (c.description != null &&
                                                    c.description!
                                                        .isNotEmpty)
                                                  Text(
                                                    c.description!,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: AppColors.label,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                if (c.hasPolyline)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      top: 4,
                                                    ),
                                                    child: Text(
                                                      'Rota çizgisi (yerel paket)',
                                                      style: const TextStyle(
                                                        color:
                                                            AppColors.primary,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            )
                                          : null,
                                    ),
                                  ),
                                  FilledButton(
                                    onPressed: canAdd
                                        ? () async {
                                            try {
                                              await userCourseRepo.addDownload(
                                                plan: plan,
                                                profileForRewards: profile,
                                                currentDownloadedCount:
                                                    downCount,
                                                existingDownloaded:
                                                    downloaded,
                                                course: c,
                                              );
                                              if (context.mounted) {
                                                _snack(
                                                  context,
                                                  '"${c.name}" indirildi. '
                                                  'Rota verisi cihaza kaydedildi.',
                                                );
                                              }
                                            } on DownloadLimitReachedException
                                                catch (e) {
                                              if (context.mounted) {
                                                _snack(
                                                    context, e.messageTr,
                                                    err: true);
                                              }
                                            } on DuplicateDownloadException
                                                catch (e) {
                                              if (context.mounted) {
                                                _snack(
                                                    context, e.messageTr,
                                                    err: true);
                                              }
                                            } catch (e) {
                                              if (context.mounted) {
                                                _snack(context, '$e',
                                                    err: true);
                                              }
                                            }
                                          }
                                        : null,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    child: Text(
                                      already
                                          ? 'İndirildi'
                                          : atCap
                                              ? 'Kota doldu'
                                              : 'İndir',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static String _catalogHint(MembershipPlan plan, int count) {
    final max = plan.maxDownloadedCourses;
    if (max == null) {
      return 'İndirilen parkur: $count (sınırsız). '
          'Katalogda encodedPolyline varsa rota cihaza yazılır; '
          'uydu karosu için ağ gerekir.';
    }
    return 'İndirilen: $count / $max. '
        'Rota çizgisi yerelde; harita altlığı Google sunucularına bağlıdır.';
  }
}
