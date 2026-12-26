import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/motion.dart';
import '../../core/widgets/glass.dart';

/// Dots and a round keypad. [onDone] gets the full PIN and returns an error to
/// show, or null when it was accepted.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, required this.length, required this.onDone, this.message, this.enabled = true, this.onBiometric, this.top, this.footer});
  final String title;
  final String? message;
  final int length;
  final Future<String?> Function(String pin) onDone;
  final bool enabled;
  final VoidCallback? onBiometric;
  final Widget? top, footer;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  String _pin = '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _add(String d) async {
    if (_busy || !widget.enabled || _pin.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = null;
    });
    if (_pin.length < widget.length) return;
    _busy = true;
    final error = await widget.onDone(_pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin = '';
      _error = error;
    });
    if (error != null) {
      HapticFeedback.heavyImpact();
      if (!Motion.off(context)) unawaited(_shake.forward(from: 0));
    }
  }

  void _delete() {
    if (_busy || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Widget _key({String? digit, IconData? icon, String? label, VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.all(7),
    child: SizedBox.square(
      dimension: 70,
      child: onTap == null
          ? null
          : Semantics(
              button: true,
              label: label ?? digit,
              excludeSemantics: true,
              onTap: onTap,
              child: Glass(
                shape: const CircleBorder(),
                onTap: onTap,
                child: Center(
                  child: digit == null
                      ? Icon(icon, size: 28)
                      : Text(
                          digit,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final note = _error ?? widget.message;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?widget.top,
            Text(widget.title, textAlign: TextAlign.center, style: text.headlineSmall),
            const SizedBox(height: 22),
            Semantics(
              label: context.t('{n} of {total} digits entered', {'n': _pin.length, 'total': widget.length}),
              liveRegion: true,
              child: AnimatedBuilder(
                animation: _shake,
                builder: (_, child) => Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 6) * 12 * (1 - _shake.value), 0), child: child),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < widget.length; i++)
                      AnimatedContainer(
                        duration: Motion.of(context, Motion.fast),
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pin.length ? scheme.primary : Colors.transparent,
                          border: Border.all(color: _error == null ? scheme.primary : scheme.error, width: 2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40, maxWidth: 340),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  note ?? '',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: _error == null ? scheme.onSurfaceVariant : scheme.error),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final row in const ['123', '456', '789'])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (final d in row.split('')) _key(digit: d, onTap: () => _add(d))],
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _key(icon: Icons.fingerprint_rounded, label: context.t('Use fingerprint or face'), onTap: widget.onBiometric),
                _key(digit: '0', onTap: () => _add('0')),
                _key(icon: Icons.backspace_outlined, label: context.t('Delete'), onTap: _delete),
              ],
            ),
            ?widget.footer,
          ],
        ),
      ),
    );
  }
}
