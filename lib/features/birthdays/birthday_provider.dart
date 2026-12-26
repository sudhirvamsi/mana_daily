import '../../shared/providers/crud_provider.dart';
import 'birthday.dart';

class BirthdayProvider extends CrudProvider<Birthday> {
  BirthdayProvider(super.repository, {super.onChanged});

  /// Nearest birthday first.
  List<Birthday> upcoming(DateTime today) => [...items]..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)));
}
