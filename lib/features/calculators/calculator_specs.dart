import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/form_kit.dart';
import '../../shared/providers/settings_provider.dart';
import 'calculator_engine.dart';
import 'calculator_screen.dart';

Currency _cur(BuildContext c) => c.read<SettingsProvider>().currency;
String _pct(num v) => '${trimNum(v)}%';

String spanText(BuildContext context, CalendarSpan s) => context.t('{y} years, {m} months, {d} days', {'y': s.years, 'm': s.months, 'd': s.days});

/// Guards against inputs so large that the answer is not a usable number.
String _money(BuildContext context, double v) {
  if (!v.isFinite || v.abs() > 1e15) throw CalcError(context.t('The result is too large to show. Try smaller numbers.'));
  return _cur(context).format(v);
}

final emiSpec = CalculatorSpec(
  type: 'emi',
  title: 'EMI Calculator',
  fields: (context, f) => [
    NumberField(f, 'amount', label: context.t('Loan amount'), prefix: _cur(context).symbol),
    NumberField(f, 'rate', label: context.t('Interest rate per year'), max: 100, allowMin: true, suffix: '%'),
    ChoiceField<bool>(f, 'years', label: context.t('Duration in'), options: {true: context.t('Years'), false: context.t('Months')}, initial: true),
    NumberField(f, 'time', label: context.t('Duration'), max: f.value<bool?>('years') ?? true ? 50 : 600, decimals: f.value<bool?>('years') ?? true),
  ],
  compute: (context, f) {
    final years = f.value<bool>('years');
    final months = (f.number('time')! * (years ? 12 : 1)).round();
    if (months < 1) throw CalcError(context.t('Duration must be at least 1 month.'));
    final r = calculateEmi(f.number('amount')!, f.number('rate')!, months);
    return CalcOutput(
      inputs: {
        'Loan amount': _money(context, r.principal),
        'Interest rate per year': _pct(f.number('rate')!),
        'Duration': context.t('{n} months', {'n': months}),
      },
      result: {'Monthly EMI': _money(context, r.emi), 'Total interest': _money(context, r.interest), 'Total payment': _money(context, r.total)},
    );
  },
);

final gstSpec = CalculatorSpec(
  type: 'gst',
  title: 'GST Calculator',
  fields: (context, f) => [
    NumberField(f, 'amount', label: context.t('Amount'), prefix: _cur(context).symbol),
    ChoiceField<double>(
      f,
      'rate',
      label: context.t('GST rate'),
      options: {
        for (final r in <double>[5, 12, 18, 28, 40]) r: _pct(r),
        -1.0: context.t('Other'),
      },
      initial: 18,
    ),
    if (f.values['rate'] == -1.0) NumberField(f, 'custom', label: context.t('GST rate'), max: 100, allowMin: true, suffix: '%'),
    ChoiceField<bool>(f, 'inclusive', label: context.t('The amount'), options: {false: context.t('Does not include GST'), true: context.t('Already includes GST')}, initial: false),
    ChoiceField<bool>(f, 'inter', label: context.t('Sale type'), options: {false: context.t('Within the state'), true: context.t('To another state')}, initial: false),
  ],
  compute: (context, f) {
    final picked = f.value<double>('rate');
    final rate = picked < 0 ? f.number('custom')! : picked;
    final inclusive = f.value<bool>('inclusive');
    final r = calculateGst(f.number('amount')!, rate, inclusive: inclusive);
    return CalcOutput(
      inputs: {'Amount': _money(context, f.number('amount')!), 'GST rate': _pct(rate), 'The amount': context.t(inclusive ? 'Already includes GST' : 'Does not include GST')},
      result: {
        'Total with GST': _money(context, r.total),
        'Price before GST': _money(context, r.net),
        'GST amount': _money(context, r.tax),
        if (f.value<bool>('inter')) 'IGST': _money(context, r.tax) else ...{'CGST': _money(context, r.half), 'SGST': _money(context, r.half)},
      },
    );
  },
);

final ageSpec = CalculatorSpec(
  type: 'age',
  title: 'Age Calculator',
  fields: (context, f) => [DateField(f, 'birth', label: context.t('Date of birth'), last: DateTime.now()), DateField(f, 'on', label: context.t('Age on date'), initial: dateOnly(DateTime.now()))],
  compute: (context, f) {
    final birth = f.value<DateTime>('birth'), on = f.value<DateTime>('on');
    if (on.isBefore(birth)) throw CalcError(context.t('The date must be after the date of birth.'));
    final r = calculateAge(birth, on);
    return CalcOutput(
      inputs: {'Date of birth': context.l10n.date(birth), 'Age on date': context.l10n.date(on)},
      result: {
        'Age': spanText(context, r.span),
        'Total months': '${r.span.years * 12 + r.span.months}',
        'Total days': '${r.totalDays}',
        'Born on': context.l10n.longDate(birth),
        'Next birthday': '${context.l10n.date(r.nextBirthday)} (${context.t('{n} days', {'n': r.daysToBirthday})})',
      },
    );
  },
);

final percentageSpec = CalculatorSpec(
  type: 'percentage',
  title: 'Percentage Calculator',
  fields: (context, f) {
    final mode = f.init<int>('mode', 0);
    return [
      ChoiceField<int>(
        f,
        'mode',
        label: context.t('What do you want to find?'),
        options: {0: context.t('% of a number'), 1: context.t('One number as % of another'), 2: context.t('% increase or decrease')},
        initial: 0,
      ),
      // Signed, because changes from or to negative values are meaningful.
      NumberField(f, 'a', label: context.t(const ['Percentage', 'Part', 'Old value'][mode]), min: -999999999, allowMin: true),
      NumberField(f, 'b', label: context.t(const ['Number', 'Whole', 'New value'][mode]), min: -999999999, allowMin: true),
    ];
  },
  compute: (context, f) {
    final a = f.number('a')!, b = f.number('b')!;
    switch (f.value<int>('mode')) {
      case 0:
        return CalcOutput(
          inputs: {'Percentage': _pct(a), 'Number': trimNum(b)},
          result: {'Result': trimNum(percentOf(a, b), 4), 'Number plus this': trimNum(b + percentOf(a, b), 4), 'Number minus this': trimNum(b - percentOf(a, b), 4)},
        );
      case 1:
        if (b == 0) throw CalcError(context.t('The whole cannot be zero.'));
        return CalcOutput(inputs: {'Part': trimNum(a), 'Whole': trimNum(b)}, result: {'Result': _pct(whatPercent(a, b))});
      default:
        if (a == 0) throw CalcError(context.t('The old value cannot be zero.'));
        final c = percentChange(a, b);
        return CalcOutput(inputs: {'Old value': trimNum(a), 'New value': trimNum(b)}, result: {c < 0 ? 'Decrease' : 'Increase': _pct(c.abs()), 'Difference': trimNum(b - a)});
    }
  },
);

final discountSpec = CalculatorSpec(
  type: 'discount',
  title: 'Discount Calculator',
  fields: (context, f) => [
    NumberField(f, 'price', label: context.t('Original price'), prefix: _cur(context).symbol),
    NumberField(f, 'off', label: context.t('Discount'), max: 100, allowMin: true, suffix: '%'),
    NumberField(f, 'extra', label: context.t('Extra discount (optional)'), max: 100, allowMin: true, required: false, suffix: '%'),
  ],
  compute: (context, f) {
    final extra = f.number('extra') ?? 0;
    final r = calculateDiscount(f.number('price')!, f.number('off')!, extra);
    return CalcOutput(
      inputs: {'Original price': _money(context, r.price), 'Discount': _pct(f.number('off')!), if (extra > 0) 'Extra discount': _pct(extra)},
      result: {'You pay': _money(context, r.finalPrice), 'You save': _money(context, r.saved), if (extra > 0) 'Total discount': _pct(r.effectivePercent)},
      note: extra > 0 ? context.t('The extra discount is taken from the already reduced price.') : null,
    );
  },
);

final interestSpec = CalculatorSpec(
  type: 'interest',
  title: 'Interest Calculator',
  fields: (context, f) => [
    ChoiceField<bool>(f, 'compound', label: context.t('Interest type'), options: {false: context.t('Simple'), true: context.t('Compound')}, initial: false),
    NumberField(f, 'amount', label: context.t('Principal amount'), prefix: _cur(context).symbol),
    ChoiceField<bool>(f, 'village', label: context.t('Rate given as'), options: {false: context.t('% per year'), true: context.t('Rupees per 100 per month')}, initial: false),
    NumberField(f, 'rate', label: context.t('Interest rate'), max: 100, allowMin: true),
    NumberField(f, 'years', label: context.t('Years'), max: 100, allowMin: true, required: false),
    NumberField(f, 'months', label: context.t('Months'), max: 1200, allowMin: true, required: false),
    if (f.values['compound'] == true)
      ChoiceField<int>(f, 'freq', label: context.t('Compounded'), options: {1: context.t('Yearly'), 2: context.t('Half-yearly'), 4: context.t('Quarterly'), 12: context.t('Monthly')}, initial: 1),
  ],
  compute: (context, f) {
    final years = (f.number('years') ?? 0) + (f.number('months') ?? 0) / 12;
    if (years <= 0) throw CalcError(context.t('Enter the years, the months, or both.'));
    final monthly = f.value<bool>('village'), compound = f.value<bool>('compound');
    final rate = f.number('rate')! * (monthly ? 12 : 1), p = f.number('amount')!;
    final r = compound ? compoundInterest(p, rate, years, f.value<int>('freq')) : simpleInterest(p, rate, years);
    return CalcOutput(
      inputs: {
        'Interest type': context.t(compound ? 'Compound' : 'Simple'),
        'Principal amount': _money(context, p),
        'Interest rate per year': _pct(rate),
        'Duration': context.t('{n} months', {'n': trimNum(years * 12)}),
        if (compound) 'Compounded': context.t(const {1: 'Yearly', 2: 'Half-yearly', 4: 'Quarterly', 12: 'Monthly'}[f.value<int>('freq')]!),
      },
      result: {'Total interest': _money(context, r.interest), 'Principal amount': _money(context, p), 'Total amount': _money(context, r.total)},
    );
  },
);

final dateDifferenceSpec = CalculatorSpec(
  type: 'date_difference',
  title: 'Date Difference',
  fields: (context, f) => [
    DateField(f, 'from', label: context.t('From date'), initial: dateOnly(DateTime.now())),
    DateField(f, 'to', label: context.t('To date')),
    SwitchField(f, 'include', label: context.t('Count both the first and last day'), initial: false),
  ],
  compute: (context, f) {
    final from = f.value<DateTime>('from'), to = f.value<DateTime>('to');
    final r = dateDifference(from, to, includeEnd: f.value('include'));
    return CalcOutput(
      inputs: {'From date': context.l10n.date(from), 'To date': context.l10n.date(to)},
      result: {
        'Total days': '${r.days}',
        'Difference': spanText(context, r.span),
        'In weeks': context.t('{w} weeks, {d} days', {'w': r.weeks, 'd': r.weekRemainder}),
      },
    );
  },
);
