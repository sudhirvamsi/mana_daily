import 'dart:convert';

import '../../shared/models/entity.dart';

/// A saved calculation. Map keys are English labels, translated when shown.
class Calculation extends Entity {
  const Calculation({this.id, required this.type, required this.inputs, required this.result, required this.createdAt});
  @override
  final int? id;
  final String type;
  final Map<String, String> inputs, result;
  final DateTime createdAt;

  factory Calculation.fromMap(Map<String, Object?> m) => Calculation(
    id: m['id'] as int,
    type: m['type']! as String,
    inputs: (jsonDecode(m['inputs']! as String) as Map).cast<String, String>(),
    result: (jsonDecode(m['result']! as String) as Map).cast<String, String>(),
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {'id': id, 'type': type, 'inputs': jsonEncode(inputs), 'result': jsonEncode(result), 'created_at': createdAt.toIso8601String()};
}
