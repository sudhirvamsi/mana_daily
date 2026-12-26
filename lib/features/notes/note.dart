import '../../shared/models/entity.dart';

class Note extends Entity {
  const Note({this.id, required this.title, required this.body, required this.category, this.pinned = false, this.favorite = false, required this.createdAt, required this.updatedAt});

  static const categories = ['Personal', 'Work', 'Ideas', 'Family', 'Study', 'Other'];

  @override
  final int? id;
  final String title, body, category;
  final bool pinned, favorite;
  final DateTime createdAt, updatedAt;

  factory Note.fromMap(Map<String, Object?> m) => Note(
    id: m['id'] as int,
    title: m['title']! as String,
    body: m['body']! as String,
    category: m['category']! as String,
    pinned: m['is_pinned'] == 1,
    favorite: m['is_favorite'] == 1,
    createdAt: DateTime.parse(m['created_at']! as String),
    updatedAt: DateTime.parse(m['updated_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'body': body,
    'category': category,
    'is_pinned': pinned ? 1 : 0,
    'is_favorite': favorite ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Note copyWith({String? title, String? body, String? category, bool? pinned, bool? favorite, DateTime? updatedAt}) => Note(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    category: category ?? this.category,
    pinned: pinned ?? this.pinned,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
