import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/services/permission_prompts.dart';
import 'todo_provider.dart';
import 'todo_task.dart';

const _priorityNames = {Priority.high: 'High', Priority.medium: 'Medium', Priority.low: 'Low'};
const _priorityColors = {Priority.high: AppColors.expense, Priority.medium: AppColors.gold, Priority.low: AppColors.slate};

class TodoScreen extends StatelessWidget {
  const TodoScreen({super.key});

  Future<void> _edit(BuildContext context, [TodoTask? task]) async {
    final p = context.read<TodoProvider>();
    final due = task?.dueAt;
    var wantsReminder = false;
    final saved = await showFormSheet(
      context,
      title: context.t(task == null ? 'Add task' : 'Edit task'),
      fields: (context, f) => [
        AppTextField(f, 'title', label: context.t('Task'), initial: task?.title ?? '', required: true),
        AppTextField(f, 'details', label: context.t('Details (optional)'), initial: task?.details ?? '', lines: 2, maxLength: 2000),
        ChoiceField<Priority>(f, 'priority', label: context.t('Priority'), options: {for (final e in _priorityNames.entries) e.key: context.t(e.value)}, initial: task?.priority ?? Priority.medium),
        DateField(f, 'date', label: context.t('Due date (optional)'), initial: due == null ? null : dateOnly(due), first: DateTime(2020), optional: true),
        if (f.values['date'] != null) ...[
          TimeField(f, 'time', label: context.t('Due time'), initial: due == null ? 9 * 60 : due.hour * 60 + due.minute),
          SwitchField(f, 'remind', label: context.t('Remind me at this time'), initial: task?.remind ?? true),
        ],
      ],
      onSave: (f) async {
        final date = f.values['date'] as DateTime?;
        final dueAt = date == null ? null : atMinute(date, f.value('time'));
        final remind = dueAt != null && f.value<bool>('remind');
        if (remind && dueAt != due && dueAt.isBefore(DateTime.now())) return context.t('Choose a time in the future for the reminder.');
        wantsReminder = remind;
        await p.save(
          TodoTask(
            id: task?.id,
            title: f.text('title'),
            details: f.text('details'),
            dueAt: dueAt,
            priority: f.value('priority'),
            remind: remind,
            done: task?.done ?? false,
            doneAt: task?.doneAt,
            createdAt: task?.createdAt ?? DateTime.now(),
          ),
        );
        return null;
      },
    );
    if (saved && wantsReminder && context.mounted) await askForReminderPermissions(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TodoProvider>();
    return DefaultTabController(
      length: 2,
      child: AppPage(
        title: context.t('To-do List'),
        onAdd: () => _edit(context),
        addLabel: context.t('Add task'),
        bottom: TabBar(
          tabs: [
            Tab(text: '${context.t('Pending')} (${p.pending.length})'),
            Tab(text: '${context.t('Completed')} (${p.completed.length})'),
          ],
        ),
        body: LoadGate(
          providers: [p],
          builder: (context) => TabBarView(
            children: [
              _list(context, p.pending, EmptyState(icon: Icons.task_alt_rounded, title: context.t('Nothing pending'), message: context.t('Add a task to plan your day.'))),
              _list(context, p.completed, EmptyState(icon: Icons.checklist_rounded, title: context.t('No completed tasks yet'))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<TodoTask> tasks, Widget empty) => tasks.isEmpty
      ? empty
      : ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: tasks.length,
          itemBuilder: (_, i) => Entrance(
            key: ValueKey(tasks[i].id),
            index: i,
            child: _TaskCard(task: tasks[i], onEdit: () => _edit(context, tasks[i])),
          ),
        );
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({required this.task, required this.onEdit});
  final TodoTask task;
  final VoidCallback onEdit;
  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  /// Shown while the tick draws, before the row moves to the other tab.
  bool? _override;

  Future<void> _toggle(bool v) async {
    if (_override != null) return;
    final p = context.read<TodoProvider>();
    setState(() => _override = v);
    await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 420)));
    await p.setDone(widget.task, v);
    if (mounted) setState(() => _override = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final p = context.read<TodoProvider>();
    final text = Theme.of(context).textTheme;
    final done = _override ?? t.done;
    final overdue = t.overdue(DateTime.now());
    final dueColor = overdue ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurfaceVariant;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(6, 8, 4, 8),
      onTap: widget.onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TickBox(value: done, label: t.title, onChanged: _toggle),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: AnimatedOpacity(
                opacity: done ? 0.5 : 1,
                duration: Motion.of(context, Motion.medium),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title, style: text.titleSmall?.copyWith(decoration: done ? TextDecoration.lineThrough : null)),
                    if (t.details.isNotEmpty) Text(t.details, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.bodySmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        _Tag(Icons.flag_rounded, context.t(_priorityNames[t.priority]!), _priorityColors[t.priority]!),
                        if (t.dueAt != null)
                          _Tag(
                            t.remind ? Icons.notifications_active_outlined : Icons.event_rounded,
                            '${overdue ? '${context.t('Overdue')} · ' : ''}${context.l10n.relative(t.dueAt!)}, ${context.l10n.time(t.dueAt!)}',
                            dueColor,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          ItemMenu(onEdit: widget.onEdit, onDelete: () => confirmDelete(context, t.title, () => p.remove(t.id!))),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 4),
      Flexible(child: Text(text, style: Theme.of(context).textTheme.labelMedium)),
    ],
  );
}
