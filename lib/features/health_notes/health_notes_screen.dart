import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import 'health_note.dart';
import 'health_note_provider.dart';

class HealthNotesScreen extends StatefulWidget {
  const HealthNotesScreen({super.key});
  @override
  State<HealthNotesScreen> createState() => _HealthNotesScreenState();
}

class _HealthNotesScreenState extends State<HealthNotesScreen> {
  String _query = '';

  Future<void> _edit([HealthNote? n]) {
    final p = context.read<HealthNoteProvider>();
    return showFormSheet(
      context,
      title: context.t(n == null ? 'Add health note' : 'Edit health note'),
      fields: (context, f) => [
        AppTextField(f, 'title', label: context.t('Title'), initial: n?.title ?? '', required: true, maxLength: 100),
        DateField(f, 'date', label: context.t('Date'), initial: n?.date ?? dateOnly(DateTime.now()), last: DateTime.now()),
        AppTextField(f, 'symptoms', label: context.t('Symptoms'), initial: n?.symptoms ?? '', lines: 2, maxLength: 2000),
        AppTextField(f, 'observations', label: context.t('Observations'), initial: n?.observations ?? '', lines: 3, maxLength: 4000),
        ChoiceField<int>(f, 'severity', label: context.t('How bad was it?'), options: {for (final (i, s) in HealthNote.severities.indexed) i: context.t(s)}, initial: n?.severity ?? 0),
      ],
      onSave: (f) async {
        await p.save(HealthNote(id: n?.id, date: f.value('date'), title: f.text('title'), symptoms: f.text('symptoms'), observations: f.text('observations'), severity: f.value('severity')));
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<HealthNoteProvider>();
    final notes = p.search(_query);
    final text = Theme.of(context).textTheme;
    const colors = [AppColors.slate, AppColors.income, AppColors.gold, AppColors.expense];
    return AppPage(
      title: context.t('Health Notes'),
      onAdd: _edit,
      addLabel: context.t('Add note'),
      body: LoadGate(
        providers: [p],
        builder: (context) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SearchField(hint: context.t('Search health notes'), onChanged: (v) => setState(() => _query = v)),
            ),
            Expanded(
              child: notes.isEmpty
                  ? EmptyState(
                      icon: Icons.note_alt_outlined,
                      title: context.t(p.items.isEmpty ? 'No health notes yet' : 'Nothing matches'),
                      message: p.items.isEmpty ? context.t('Note symptoms by date so you can show your doctor.') : null,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                      itemCount: notes.length + 1,
                      itemBuilder: (_, i) {
                        if (i == notes.length) return const HealthDisclaimer();
                        final n = notes[i];
                        return Column(
                          key: ValueKey(n.id),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (i == 0 || !sameDay(notes[i - 1].date, n.date)) SectionTitle(context.l10n.relative(n.date)),
                            Entrance(
                              index: i,
                              child: AppCard(
                                padding: const EdgeInsets.fromLTRB(16, 6, 4, 14),
                                onTap: () => _edit(n),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.circle, size: 10, color: colors[n.severity]),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(n.title, style: text.titleMedium)),
                                        if (n.severity > 0) Text(context.t(HealthNote.severities[n.severity]), style: text.labelMedium),
                                        ItemMenu(onEdit: () => _edit(n), onDelete: () => confirmDelete(context, n.title, () => p.remove(n.id!))),
                                      ],
                                    ),
                                    if (n.symptoms.isNotEmpty) Text('${context.t('Symptoms')}: ${n.symptoms}', style: text.bodyMedium),
                                    if (n.observations.isNotEmpty) Text(n.observations, style: text.bodyMedium),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
