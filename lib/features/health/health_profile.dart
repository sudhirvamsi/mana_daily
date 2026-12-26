/// One row of personal health settings.
class HealthProfile {
  const HealthProfile({
    this.heightCm,
    this.targetWeight,
    this.waterGoalMl = 2500,
    this.glassMl = 250,
    this.waterStart = 480,
    this.waterEnd = 1260,
    this.waterInterval = 120,
    this.stepGoal = 6000,
    this.strideCm,
    this.useHealthConnect = false,
  });

  final double? heightCm, targetWeight, strideCm;
  final int waterGoalMl, glassMl, waterStart, waterEnd, waterInterval, stepGoal;
  final bool useHealthConnect;

  /// Measured stride, or an estimate from height, or a typical adult stride.
  double get effectiveStrideCm => strideCm ?? (heightCm == null ? 70 : heightCm! * 0.414);
  double distanceKm(int steps) => steps * effectiveStrideCm / 100000;

  factory HealthProfile.fromMap(Map<String, Object?> m) => HealthProfile(
    heightCm: (m['height_cm'] as num?)?.toDouble(),
    targetWeight: (m['target_weight'] as num?)?.toDouble(),
    waterGoalMl: m['water_goal_ml']! as int,
    glassMl: m['glass_ml']! as int,
    waterStart: m['water_start']! as int,
    waterEnd: m['water_end']! as int,
    waterInterval: m['water_interval']! as int,
    stepGoal: m['step_goal']! as int,
    strideCm: (m['stride_cm'] as num?)?.toDouble(),
    useHealthConnect: m['use_health_connect'] == 1,
  );

  Map<String, Object?> toMap() => {
    'id': 1,
    'height_cm': heightCm,
    'target_weight': targetWeight,
    'water_goal_ml': waterGoalMl,
    'glass_ml': glassMl,
    'water_start': waterStart,
    'water_end': waterEnd,
    'water_interval': waterInterval,
    'step_goal': stepGoal,
    'stride_cm': strideCm,
    'use_health_connect': useHealthConnect ? 1 : 0,
  };
}
