class StepLog {
  const StepLog({required this.date, required this.steps, required this.source});
  final DateTime date;
  final int steps;

  /// 'sensor', 'manual' or 'health_connect'.
  final String source;

  factory StepLog.fromMap(Map<String, Object?> m) => StepLog(date: DateTime.parse(m['date']! as String), steps: m['steps']! as int, source: m['source']! as String);
}
