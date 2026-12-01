import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore `routes/{routeId}/comments/{commentId}`
class RouteComment {
  const RouteComment({
    required this.id,
    required this.uid,
    required this.displayName,
    required this.text,
    required this.createdAt,
    this.editedAt,
    this.status = 'published',
  });

  final String id;
  final String uid;
  final String displayName;
  final String text;
  final DateTime createdAt;
  final DateTime? editedAt;
  /// `published` | `hidden`
  final String status;

  bool get isHidden => status == 'hidden';

  factory RouteComment.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return RouteComment(
      id: d.id,
      uid: m['uid'] as String? ?? '',
      displayName: (m['displayName'] as String?) ?? '',
      text: (m['text'] as String?) ?? '',
      createdAt: (m['createdAt'] as Timestamp?)?.toDate() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      editedAt: (m['editedAt'] as Timestamp?)?.toDate(),
      status: (m['status'] as String?) ?? 'published',
    );
  }
}

