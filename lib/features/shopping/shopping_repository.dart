import '../../core/database/crud_repository.dart';
import 'shopping_item.dart';

class ShoppingRepository extends CrudRepository<ShoppingItem> {
  ShoppingRepository(super.database) : super(table: 'shopping_items', fromMap: ShoppingItem.fromMap, orderBy: 'is_purchased, created_at DESC');

  /// Moves everything ticked into history.
  Future<void> archivePurchased() async => (await database.db).update(table, {'is_archived': 1}, where: 'is_purchased = 1 AND is_archived = 0');

  Future<void> clearHistory() async => (await database.db).delete(table, where: 'is_archived = 1');
}
