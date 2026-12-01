import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/course_bundle.dart';

/// İndirilen parkur meta + rota (JSON), cihaz dosya sisteminde.
abstract final class CourseLocalStore {
  static Future<Directory> _userDir(String uid) async {
    final root = await getApplicationDocumentsDirectory();
    final d = Directory('${root.path}/offnav_course_bundles/$uid');
    if (!await d.exists()) {
      await d.create(recursive: true);
    }
    return d;
  }

  static Future<void> writeBundle(String uid, CourseBundle bundle) async {
    final dir = await _userDir(uid);
    final file = File('${dir.path}/${bundle.catalogCourseId}.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(bundle.toJson()),
    );
  }

  static Future<CourseBundle?> readBundle(
    String uid,
    String catalogCourseId,
  ) async {
    try {
      if (catalogCourseId.isEmpty) return null;
      final dir = await _userDir(uid);
      final file = File('${dir.path}/$catalogCourseId.json');
      if (!await file.exists()) return null;
      final map =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return CourseBundle.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> deleteBundle(String uid, String catalogCourseId) async {
    if (catalogCourseId.isEmpty) return;
    try {
      final dir = await _userDir(uid);
      final file = File('${dir.path}/$catalogCourseId.json');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// `user_route_*` ile kaydedilen GPS rotaları (dosya adı `.json`).
  static Future<List<CourseBundle>> listRecordedRoutes(String uid) async {
    final dir = await _userDir(uid);
    final list = <CourseBundle>[];
    if (!await dir.exists()) return list;
    await for (final ent in dir.list(followLinks: false)) {
      if (ent is! File || !ent.path.endsWith('.json')) continue;
      try {
        final map =
            jsonDecode(await ent.readAsString()) as Map<String, dynamic>;
        final b = CourseBundle.fromJson(map);
        if (b.catalogCourseId.startsWith('user_route_')) {
          list.add(b);
        }
      } catch (_) {}
    }
    list.sort((a, b) => b.catalogCourseId.compareTo(a.catalogCourseId));
    return list;
  }
}
