import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/services/permission_prompts.dart';
import 'birthday.dart';
import 'birthday_provider.dart';

String daysLeftText(BuildContext context, int days) => switch (days) {
  0 => context.t('Today!'),
  1 => context.t('Tomorrow'),
  _ => context.t('In {n} days', {'n': days}),
};

class BirthdaysScreen extends StatelessWidget {
  const BirthdaysScreen({super.key});

  Future<void> _edit(BuildContext context, [Birthday? b]) async {
    final p = context.read<BirthdayProvider>();
    var remind = false;
    final saved = await showFormSheet(
      context,
      title: context.t(b == null ? 'Add birthday' : 'Edit birthday'),
      fields: (context, f) => [
        AppTextField(f, 'name', label: context.t('Name'), initial: b?.name ?? '', required: true, maxLength: 80, icon: Icons.person_outline_rounded),
        DateField(f, 'date', label: context.t('Date of birth'), initial: b?.date, last: DateTime.now()),
        SwitchField(f, 'remind', label: context.t('Remind me every year'), initial: b?.remind ?? true),
        if (f.values['remind'] == true) ...[
          ChoiceField<int>(
            f,
            'before',
            label: context.t('When'),
            options: {0: context.t('Same day'), 1: context.t('1 day before'), 3: context.t('3 days before'), 7: context.t('1 week before')},
            initial: b?.daysBefore ?? 0,
          ),
          TimeField(f, 'time', label: context.t('Time'), initial: b?.remindMinute ?? 540),
        ],
        AppTextField(f, 'notes', label: context.t('Notes (optional)'), initial: b?.notes ?? '', maxLength: 500),
      ],
      onSave: (f) async {
        remind = f.value('remind');
        await p.save(
          Birthday(
            id: b?.id,
            name: f.text('name'),
            date: f.value('date'),
            notes: f.text('notes'),
            remind: remind,
            daysBefore: f.values['before'] as int? ?? b?.daysBefore ?? 0,
            remindMinute: f.values['time'] as int? ?? b?.remindMinute ?? 540,
          ),
        );
        return null;
      },
    );
    if (saved && remind && context.mounted) await askForReminderPermissions(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BirthdayProvider>();
    final today = dateOnly(DateTime.now());
    final list = p.upcoming(today);
    final text = Theme.of(context).textTheme;
    return AppPage(
      title: context.t('Birthday Reminders'),
      onAdd: () => _edit(context),
      addLabel: context.t('Add birthday'),
      body: LoadGate(
        providers: [p],
        builder: (context) => list.isEmpty
            ? EmptyState(icon: Icons.cake_outlined, title: context.t('No birthdays saved'), message: context.t('Save the birthdays you never want to miss.'))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final b = list[i];
                  final days = b.daysLeft(today);
                  return Entrance(
                    key: ValueKey(b.id),
                    index: i,
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                      onTap: () => _edit(context, b),
                      child: Row(
                        children: [
                          IconBadge(Icons.cake_rounded, color: days == 0 ? AppColors.gold : null, size: 48),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(b.name, style: text.titleMedium),
                                Text('${context.l10n.date(b.date)} · ${context.t('Age {n}', {'n': b.age(today)})}', style: text.bodySmall),
                                const SizedBox(height: 4),
                                Text(
                                  '${daysLeftText(context, days)} · ${context.t('turns {n}', {'n': b.turning(today)})}',
                                  style: text.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
                                ),
                              ],
                            ),
                          ),
                          if (b.remind) Icon(Icons.notifications_active_outlined, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ItemMenu(onEdit: () => _edit(context, b), onDelete: () => confirmDelete(context, b.name, () => p.remove(b.id!))),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
