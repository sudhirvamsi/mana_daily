import '../../core/utils/dates.dart';
import '../../shared/providers/crud_provider.dart';
import 'shopping_item.dart';
import 'shopping_repository.dart';

class ShoppingProvider extends CrudProvider<ShoppingItem> {
  ShoppingProvider(ShoppingRepository super.repository) : _repo = repository;
  final ShoppingRepository _repo;

  List<ShoppingItem> get active => [
    for (final i in items)
      if (!i.archived) i,
  ];
  int get total => active.fold(0, (a, i) => a + i.total);
  int get spent => active.where((i) => i.purchased).fold(0, (a, i) => a + i.total);

  /// Finished shopping trips, newest day first.
  Map<DateTime, List<ShoppingItem>> get history {
    final done = [
      for (final i in items)
        if (i.archived) i,
    ]..sort((a, b) => b.purchasedAt!.compareTo(a.purchasedAt!));
    final byDay = <DateTime, List<ShoppingItem>>{};
    for (final i in done) {
      byDay.putIfAbsent(dateOnly(i.purchasedAt!), () => []).add(i);
    }
    return byDay;
  }

  Future<void> setPurchased(ShoppingItem i, bool v) =>
      save(ShoppingItem(id: i.id, name: i.name, quantity: i.quantity, unit: i.unit, price: i.price, purchased: v, purchasedAt: v ? DateTime.now() : null, createdAt: i.createdAt));

  Future<void> addAgain(ShoppingItem i) => save(ShoppingItem(name: i.name, quantity: i.quantity, unit: i.unit, price: i.price, createdAt: DateTime.now()));

  Future<void> finish() async {
    await _repo.archivePurchased();
    await changed();
  }

  Future<void> clearHistory() async {
    await _repo.clearHistory();
    await changed();
  }
}
