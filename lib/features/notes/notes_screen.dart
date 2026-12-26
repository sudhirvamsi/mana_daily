import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import 'note.dart';
import 'note_provider.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _query = '';
  String? _filter;

  void _open([Note? note, Rect? origin]) => Navigator.push(
    context,
    RevealRoute<void>(
      world: World.daily,
      origin: origin,
      builder: (_) => NoteEditor(note: note),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<NoteProvider>();
    final notes = p.search(_query, _filter);
    return AppPage(
      title: context.t('Personal Notes'),
      onAdd: _open,
      addLabel: context.t('Add note'),
      body: LoadGate(
        providers: [p],
        builder: (context) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  SearchField(hint: context.t('Search notes'), onChanged: (v) => setState(() => _query = v)),
                  FilterChips<String?>(
                    options: {null: context.t('All'), 'favorites': context.t('Favourites'), for (final c in Note.categories) c: context.t(c)},
                    value: _filter,
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ],
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? EmptyState(
                      icon: Icons.sticky_note_2_outlined,
                      title: context.t(p.items.isEmpty ? 'No notes yet' : 'Nothing matches'),
                      message: context.t(p.items.isEmpty ? 'Write your first note and it will stay on this phone.' : 'Try another word or category.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: notes.length,
                      itemBuilder: (_, i) => Entrance(
                        key: ValueKey(notes[i].id),
                        index: i,
                        child: _NoteCard(note: notes[i], onOpen: _open),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onOpen});
  final Note note;
  final void Function(Note, Rect?) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.read<NoteProvider>();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 14),
      onTap: () => onOpen(note, RevealRoute.originOf(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (note.pinned)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.push_pin_rounded, size: 16, color: AppColors.gold),
                ),
              Expanded(
                child: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleMedium),
              ),
              IconButton(
                tooltip: context.t('Favourite'),
                onPressed: () => p.toggleFavorite(note),
                icon: AnimatedSwitcher(
                  duration: Motion.of(context, Motion.medium),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: Icon(note.favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded, key: ValueKey(note.favorite), color: note.favorite ? AppColors.rose : scheme.onSurfaceVariant),
                ),
              ),
              ItemMenu(
                extra: {context.t(note.pinned ? 'Unpin' : 'Pin'): () => p.togglePin(note)},
                onEdit: () => onOpen(note, null),
                onDelete: () => confirmDelete(context, note.title, () => p.remove(note.id!)),
              ),
            ],
          ),
          if (note.body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 10),
              child: Text(
                note.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          Text('${context.t(note.category)} · ${context.l10n.relative(note.updatedAt)}', style: text.labelMedium?.copyWith(color: scheme.primary)),
        ],
      ),
    );
  }
}

class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, this.note});
  final Note? note;
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  final _form = FormCtrl();
  final _key = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  bool get _dirty => _form.text('title') != (widget.note?.title ?? '') || _form.text('body') != (widget.note?.body ?? '') || (widget.note != null && _form.values['category'] != widget.note!.category);

  Future<void> _save() async {
    if (_busy || !_key.currentState!.validate()) return;
    setState(() => _busy = true);
    final now = DateTime.now();
    final base = widget.note ?? Note(title: '', body: '', category: Note.categories.first, createdAt: now, updatedAt: now);
    try {
      await context.read<NoteProvider>().save(base.copyWith(title: _form.text('title'), body: _form.text('body'), category: _form.value('category'), updatedAt: now));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, context.t('Something went wrong. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) async {
      if (popped) return;
      final leave = !_dirty || await confirm(context, title: context.t('Discard changes?'), message: context.t('Your changes to this note have not been saved.'), action: context.t('Discard'));
      if (leave && context.mounted) Navigator.of(context).pop();
    },
    child: AppPage(
      title: context.t(widget.note == null ? 'New note' : 'Edit note'),
      actions: [TextButton(onPressed: _busy ? null : _save, child: Text(context.t('Save')))],
      body: Form(
        key: _key,
        child: ListenableBuilder(
          listenable: _form,
          builder: (context, _) => ListView(
            padding: pagePadding,
            children: [
              AppTextField(_form, 'title', label: context.t('Title'), initial: widget.note?.title ?? '', required: true),
              ChoiceField<String>(
                _form,
                'category',
                label: context.t('Category'),
                options: {for (final c in Note.categories) c: context.t(c)},
                initial: widget.note?.category ?? Note.categories.first,
              ),
              AppTextField(_form, 'body', label: context.t('Write here'), initial: widget.note?.body ?? '', lines: 10, maxLength: 20000),
            ],
          ),
        ),
      ),
    ),
  );
}
