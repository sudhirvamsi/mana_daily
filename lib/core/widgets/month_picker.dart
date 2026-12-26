import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/motion.dart';

class MonthPicker extends StatelessWidget {
  const MonthPicker({super.key, required this.month, required this.onChanged});
  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(tooltip: context.t('Previous month'), icon: const Icon(Icons.chevron_left_rounded), onPressed: () => onChanged(DateTime(month.year, month.month - 1))),
      Expanded(
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          child: Text(context.l10n.month(month), key: ValueKey(month), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      IconButton(tooltip: context.t('Next month'), icon: const Icon(Icons.chevron_right_rounded), onPressed: () => onChanged(DateTime(month.year, month.month + 1))),
    ],
  );
}
