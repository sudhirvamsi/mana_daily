/// One water reminder: how much to drink at [minute] of the day, and the total
/// for the day after it.
typedef WaterDrink = ({int minute, int ml, int total});

/// Shares the daily goal over the reminders of a day: the same round amount each
/// time, and what is left with the last one.
List<WaterDrink> planWater({required int goalMl, required int start, required int end, required int every}) {
  if (end < start || every <= 0) return const [];
  final count = (end - start) ~/ every + 1;
  var each = (goalMl / count / 10).round() * 10;
  if (each == 0 || each * (count - 1) >= goalMl) each = goalMl ~/ count;
  int total(int n) => n == count ? goalMl : each * n;
  return [for (var i = 0; i < count; i++) (minute: start + i * every, ml: total(i + 1) - total(i), total: total(i + 1))];
}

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

  List<WaterDrink> get waterPlan => planWater(goalMl: waterGoalMl, start: waterStart, end: waterEnd, every: waterInterval);

  /// What to drink at one time: the amount the reminders ask for, or a glass.
  int servingMl({required bool reminders}) => (reminders ? waterPlan.firstOrNull?.ml : null) ?? glassMl;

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
