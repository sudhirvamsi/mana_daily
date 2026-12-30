import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import '../database/crud_repository.dart';
import '../l10n/l10n.dart';
import '../utils/dates.dart';
import 'common.dart';

/// Holds the values of one form. Text fields use controllers, everything else
/// lives in [values].
class FormCtrl extends ChangeNotifier {
  final Map<String, TextEditingController> _text = {};
  final Map<String, Object?> values = {};

  TextEditingController controller(String key, [String initial = '']) => _text.putIfAbsent(key, () => TextEditingController(text: initial));

  String text(String key) => _text[key]?.text.trim() ?? '';
  void setText(String key, String value) => controller(key).text = value;
  double? number(String key) => parseNumber(text(key));
  T value<T>(String key) => values[key] as T;
  T init<T>(String key, T initial) => values.putIfAbsent(key, () => initial) as T;

  void set(String key, Object? value) {
    values[key] = value;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Accepts "1,25,000.50" as well as plain numbers.
double? parseNumber(String s) {
  final v = double.tryParse(s.replaceAll(',', '').trim());
  return v == null || !v.isFinite ? null : v;
}

class AppTextField extends StatelessWidget {
  const AppTextField(this.form, this.name, {super.key, required this.label, this.initial = '', this.required = false, this.lines = 1, this.maxLength = 200, this.icon});
  final FormCtrl form;
  final String name, label, initial;
  final bool required;
  final int lines, maxLength;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => _FieldPad(
    child: TextFormField(
      controller: form.controller(name, initial),
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 6,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: lines == 1 ? TextInputAction.next : TextInputAction.newline,
      inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
      decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon), alignLabelWithHint: true),
      validator: (v) => required && (v == null || v.trim().isEmpty) ? context.t('This field is required') : null,
    ),
  );
}

/// Digits laid out by [format] while typing, such as "4111 1111". Not offered
/// to the keyboard's dictionary.
class CodeField extends StatelessWidget {
  const CodeField(this.form, this.name, {super.key, required this.label, required this.format, this.initial = '', this.hint, this.secret = false, this.validator, this.suffix});
  final FormCtrl form;
  final String name, label, initial;
  final String? hint;
  final String Function(String) format;
  final bool secret;
  final String? Function(String)? validator;

  /// Drawn again with every digit.
  final Widget? Function(String text)? suffix;

  @override
  Widget build(BuildContext context) {
    final controller = form.controller(name, initial);
    return _FieldPad(
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) {
          final end = suffix?.call(value.text);
          return TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            obscureText: secret,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [_CodeFormatter(format)],
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              suffixIcon: end == null ? null : Padding(padding: const EdgeInsets.only(left: 8, right: 14), child: Center(widthFactor: 1, child: end)),
            ),
            validator: (v) => validator?.call((v ?? '').trim()),
          );
        },
      ),
    );
  }
}

class _CodeFormatter extends TextInputFormatter {
  _CodeFormatter(this.format);
  final String Function(String) format;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final text = format(now.text);
    // Keeps the cursor behind the same number of digits.
    final cursor = now.selection.end.clamp(0, now.text.length);
    final after = now.text.substring(cursor).replaceAll(RegExp('[^0-9]'), '').length;
    var at = text.length;
    for (var left = after; left > 0 && at > 0; at--) {
      if (RegExp('[0-9]').hasMatch(text[at - 1])) left--;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at),
    );
  }
}

class NumberField extends StatelessWidget {
  const NumberField(
    this.form,
    this.name, {
    super.key,
    required this.label,
    this.initial,
    this.min = 0,
    this.max = 999999999,
    this.required = true,
    this.decimals = true,
    this.allowMin = false,
    this.prefix,
    this.suffix,
    this.onChanged,
  });
  final FormCtrl form;
  final String name, label;
  final num? initial;
  final num min, max;

  /// Whether [min] itself is a valid entry.
  final bool allowMin;
  final bool required, decimals;
  final String? prefix, suffix;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => _FieldPad(
    child: TextFormField(
      controller: form.controller(name, initial == null ? '' : trimNum(initial!)),
      keyboardType: TextInputType.numberWithOptions(decimal: decimals, signed: min < 0),
      textInputAction: TextInputAction.next,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimals ? r'[0-9.,\-]' : r'[0-9]')), LengthLimitingTextInputFormatter(15)],
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label, prefixText: prefix, suffixText: suffix),
      validator: (raw) {
        if (raw == null || raw.trim().isEmpty) return required ? context.t('This field is required') : null;
        final v = parseNumber(raw);
        if (v == null) return context.t('Enter a valid number');
        if (allowMin ? v < min : v <= min) {
          return context.t(allowMin ? 'Enter {n} or more' : 'Enter a number greater than {n}', {'n': trimNum(min)});
        }
        if (v > max) return context.t('Enter {n} or less', {'n': trimNum(max)});
        return null;
      },
    ),
  );
}

class DateField extends StatelessWidget {
  const DateField(this.form, this.name, {super.key, required this.label, this.initial, this.first, this.last, this.optional = false});
  final FormCtrl form;
  final String name, label;
  final DateTime? initial, first, last;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final value = form.init<DateTime?>(name, initial);
    return FormField<DateTime>(
      key: ValueKey('date-$name'),
      validator: (_) => !optional && form.values[name] == null ? context.t('Choose a date') : null,
      builder: (state) => _PickerBox(
        label: label,
        text: value == null ? null : context.l10n.date(value),
        icon: Icons.calendar_today_rounded,
        error: value == null ? state.errorText : null,
        onClear: optional && value != null ? () => form.set(name, null) : null,
        onTap: () async {
          final lo = first ?? DateTime(1900), hi = last ?? DateTime(2100, 12, 31);
          var start = value ?? DateTime.now();
          if (start.isBefore(lo)) start = lo;
          if (start.isAfter(hi)) start = hi;
          final d = await showDatePicker(context: context, initialDate: start, firstDate: lo, lastDate: hi);
          if (d != null) form.set(name, dateOnly(d));
        },
      ),
    );
  }
}

/// Stores minutes after midnight.
class TimeField extends StatelessWidget {
  const TimeField(this.form, this.name, {super.key, required this.label, required this.initial});
  final FormCtrl form;
  final String name, label;
  final int initial;

  @override
  Widget build(BuildContext context) {
    final value = form.init<int>(name, initial);
    return _PickerBox(
      label: label,
      text: context.l10n.minute(value),
      icon: Icons.schedule_rounded,
      onTap: () async {
        final m = await pickMinute(context, value);
        if (m != null) form.set(name, m);
      },
    );
  }
}

Future<int?> pickMinute(BuildContext context, int initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

class ChoiceField<V> extends StatelessWidget {
  const ChoiceField(this.form, this.name, {super.key, required this.label, required this.options, required this.initial, this.icons = const {}});
  final FormCtrl form;
  final String name, label;
  final Map<V, String> options;
  final Map<V, IconData> icons;
  final V initial;

  @override
  Widget build(BuildContext context) {
    final value = form.init<V>(name, initial);
    return _FieldPad(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in options.entries)
                ChoiceChip(
                  avatar: icons[e.key] == null ? null : Icon(icons[e.key], size: 18, color: e.key == value ? Theme.of(context).colorScheme.onPrimary : null),
                  label: Text(e.value),
                  selected: e.key == value,
                  onSelected: (_) => form.set(name, e.key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class SwitchField extends StatelessWidget {
  const SwitchField(this.form, this.name, {super.key, required this.label, required this.initial});
  final FormCtrl form;
  final String name, label;
  final bool initial;

  @override
  Widget build(BuildContext context) =>
      SwitchListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 4), title: Text(label), value: form.init<bool>(name, initial), onChanged: (v) => form.set(name, v));
}

class _FieldPad extends StatelessWidget {
  const _FieldPad({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
}

class _PickerBox extends StatelessWidget {
  const _PickerBox({required this.label, required this.text, required this.icon, required this.onTap, this.onClear, this.error});
  final String label;
  final String? text, error;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => _FieldPad(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InputDecorator(
        isEmpty: text == null,
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          suffixIcon: onClear == null ? Icon(icon, size: 20) : IconButton(icon: const Icon(Icons.close_rounded, size: 20), tooltip: context.t('Clear'), onPressed: onClear),
        ),
        child: text == null ? null : Text(text!, style: Theme.of(context).textTheme.bodyLarge),
      ),
    ),
  );
}

/// Bottom-sheet form with validation, saving state and error reporting.
/// [onSave] returns an error message to keep the sheet open, or null to close.
Future<bool> showFormSheet(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext context, FormCtrl form) fields,
  required Future<String?> Function(FormCtrl form) onSave,
  String? saveLabel,
}) async =>
    await showGlassSheet<bool>(
      context: context,
      builder: (_) => _FormSheet(title: title, fields: fields, onSave: onSave, saveLabel: saveLabel),
    ) ??
    false;

class _FormSheet extends StatefulWidget {
  const _FormSheet({required this.title, required this.fields, required this.onSave, this.saveLabel});
  final String title;
  final String? saveLabel;
  final List<Widget> Function(BuildContext, FormCtrl) fields;
  final Future<String?> Function(FormCtrl) onSave;

  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  final _form = FormCtrl();
  final _key = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_key.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.onSave(_form);
    } on DuplicateRecordException {
      if (mounted) error = context.t('This is already saved.');
    } catch (e, s) {
      debugPrint('Save failed: $e\n$s');
      if (mounted) error = context.t('Something went wrong. Please try again.');
    }
    if (!mounted) return;
    if (error == null) {
      HapticFeedback.lightImpact();
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Form(
      key: _key,
      autovalidateMode: AutovalidateMode.onUnfocus,
      child: ListenableBuilder(
        listenable: _form,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 18),
              ...widget.fields(context, _form),
              if (_error != null) NoticeCard(_error!, icon: Icons.error_outline_rounded),
              const SizedBox(height: 6),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(widget.saveLabel ?? context.t('Save')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
