import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/celebration.dart';
import '../health/health_profile_provider.dart';
import 'walking_provider.dart';

/// Celebrates the step goal once a day. If it was reached while the page was
/// closed, that plays on opening.
class GoalCelebration extends StatelessWidget {
  const GoalCelebration({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    final goal = context.watch<HealthProfileProvider>().profile.stepGoal;
    return Celebration(due: p.goalToCelebrate, message: context.t('{n} steps today. Well done!', {'n': goal}), onPlay: p.goalCelebrated);
  }
}
