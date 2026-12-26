import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../calculators/calculation.dart';
import '../calculators/calculation_provider.dart';
import '../calculators/calculator_screen.dart';
import '../health/health_profile_provider.dart';
import '../weight/weight_provider.dart';
import 'bmi.dart';

class BmiScreen extends StatefulWidget {
  const BmiScreen({super.key});
  @override
  State<BmiScreen> createState() => _BmiScreenState();
}

class _BmiScreenState extends State<BmiScreen> {
  final _form = FormCtrl();
  final _key = GlobalKey<FormState>();
  BmiResult? _result;

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _clear() {
    if (_result != null) setState(() => _result = null);
  }

  Future<void> _calculate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_key.currentState!.validate()) return;
    final cm = _form.value<bool>('metric') ? _form.number('cm')! : feetToCm(_form.number('ft')!, _form.number('in') ?? 0);
    final kg = _form.number('kg')!;
    final r = calculateBmi(cm, kg);
    setState(() => _result = r);
    final history = context.read<CalculationProvider>();
    final profile = context.read<HealthProfileProvider>();
    final category = context.t(r.category.label);
    await profile.update({'height_cm': cm});
    await history.record(
      Calculation(type: 'bmi', inputs: {'Height': '${trimNum(cm, 1)} cm', 'Weight': '${trimNum(kg)} kg'}, result: {'BMI': r.value.toStringAsFixed(1), 'Category': category}, createdAt: DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<HealthProfileProvider>();
    final weights = context.watch<WeightProvider>();
    final text = Theme.of(context).textTheme;
    final r = _result;
    return AppPage(
      title: context.t('BMI Calculator'),
      actions: [
        IconButton(
          tooltip: context.t('History'),
          icon: const Icon(Icons.history_rounded),
          onPressed: () => Navigator.push(
            context,
            RevealRoute<void>(
              world: World.health,
              builder: (_) => const CalculationHistoryScreen(type: 'bmi', title: 'BMI Calculator'),
            ),
          ),
        ),
      ],
      body: LoadGate(
        providers: [profile, weights],
        builder: (context) => Form(
          key: _key,
          onChanged: _clear,
          child: ListView(
            padding: pagePadding,
            children: [
              ListenableBuilder(
                listenable: _form,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChoiceField<bool>(_form, 'metric', label: context.t('Height in'), options: {true: context.t('Centimetres'), false: context.t('Feet and inches')}, initial: true),
                    if (_form.value<bool?>('metric') ?? true)
                      NumberField(_form, 'cm', label: context.t('Height'), initial: profile.profile.heightCm, min: 50, max: 272, allowMin: true, suffix: 'cm')
                    else
                      Row(
                        children: [
                          Expanded(child: NumberField(_form, 'ft', label: context.t('Feet'), min: 2, max: 8, allowMin: true, decimals: false)),
                          const SizedBox(width: 12),
                          Expanded(child: NumberField(_form, 'in', label: context.t('Inches'), max: 11.99, allowMin: true, required: false)),
                        ],
                      ),
                    NumberField(_form, 'kg', label: context.t('Weight'), initial: weights.latest?.kg, min: 2, max: 500, allowMin: true, suffix: 'kg'),
                  ],
                ),
              ),
              FilledButton(onPressed: _calculate, child: Text(context.t('Calculate'))),
              const SizedBox(height: 18),
              if (r != null)
                Entrance(
                  key: ObjectKey(r),
                  child: AppCard(
                    child: Column(
                      children: [
                        CountUp(r.value, format: (v) => v.toStringAsFixed(1), style: text.displaySmall),
                        Text(context.t(r.category.label), style: text.titleMedium),
                        const SizedBox(height: 16),
                        _BmiScale(value: r.value),
                        const SizedBox(height: 16),
                        InfoRow(context.t('Normal weight for your height'), '${trimNum(r.minWeight, 1)} – ${trimNum(r.maxWeight, 1)} kg'),
                      ],
                    ),
                  ),
                ),
              NoticeCard(context.t('These categories are for adults. BMI for children is read differently.')),
              const HealthDisclaimer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _BmiScale extends StatelessWidget {
  const _BmiScale({required this.value});
  final double value;
  static const _lo = 14.0, _hi = 40.0;

  @override
  Widget build(BuildContext context) {
    const bands = [(18.5, AppColors.water), (25.0, AppColors.income), (30.0, AppColors.gold), (_hi, AppColors.expense)];
    var from = _lo;
    return LayoutBuilder(
      builder: (context, c) => Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ((value - _lo) / (_hi - _lo)).clamp(0, 1)),
            duration: Motion.of(context, const Duration(milliseconds: 900)),
            curve: Curves.easeOutBack,
            builder: (_, v, _) => Align(alignment: Alignment(v.clamp(0, 1) * 2 - 1, 0), child: const Icon(Icons.arrow_drop_down_rounded, size: 34)),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                for (final (end, color) in bands)
                  Expanded(
                    flex: () {
                      final w = ((end - from) * 10).round();
                      from = end;
                      return w;
                    }(),
                    child: Container(height: 12, color: color),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (final s in const ['18.5', '25', '30']) Text(s, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ],
      ),
    );
  }
}
