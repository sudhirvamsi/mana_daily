import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/form_kit.dart';
import 'bank_account_provider.dart';

const _unset = -1, _none = 0;

/// Asks which bank the money moved through. Hidden for cash, and until an
/// account has been added. With several accounts nothing is chosen in advance,
/// so that a balance never changes by accident.
class AccountField extends StatelessWidget {
  const AccountField(this.form, {super.key, required this.isNew, this.accountId});
  final FormCtrl form;
  final bool isNew;
  final int? accountId;

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<BankAccountProvider>().items;
    if (accounts.isEmpty || form.values['method'] == 'Cash') return const SizedBox();
    return ChoiceField<int>(
      form,
      'account',
      label: context.t('Bank account'),
      options: {for (final a in accounts) a.id!: a.label, _none: context.t('None')},
      initial: accountId ?? (!isNew ? _none : (accounts.length == 1 ? accounts.single.id! : _unset)),
    );
  }

  static bool missing(FormCtrl form) => form.values['method'] != 'Cash' && form.values['account'] == _unset;

  /// The chosen account. Keeps [old] if the question was never shown.
  static int? chosen(FormCtrl form, {int? old}) {
    if (form.values['method'] == 'Cash') return null;
    final id = form.values['account'] as int?;
    return id == null ? old : (id > 0 ? id : null);
  }
}
