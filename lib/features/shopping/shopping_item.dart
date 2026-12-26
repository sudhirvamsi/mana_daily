import '../../shared/models/entity.dart';

class ShoppingItem extends Entity {
  const ShoppingItem({this.id, required this.name, this.quantity = 1, this.unit = 'pcs', this.price = 0, this.purchased = false, this.purchasedAt, this.archived = false, required this.createdAt});

  static const units = ['pcs', 'kg', 'g', 'L', 'ml', 'pack', 'dozen'];

  @override
  final int? id;
  final String name, unit;
  final double quantity;

  /// Price of one unit, in minor currency units.
  final int price;
  final bool purchased, archived;
  final DateTime? purchasedAt;
  final DateTime createdAt;

  int get total => (price * quantity).round();

  factory ShoppingItem.fromMap(Map<String, Object?> m) => ShoppingItem(
    id: m['id'] as int,
    name: m['name']! as String,
    quantity: (m['quantity']! as num).toDouble(),
    unit: m['unit']! as String,
    price: m['price']! as int,
    purchased: m['is_purchased'] == 1,
    purchasedAt: m['purchased_at'] == null ? null : DateTime.parse(m['purchased_at']! as String),
    archived: m['is_archived'] == 1,
    createdAt: DateTime.parse(m['created_at']! as String),
  );

  @override
  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'price': price,
    'is_purchased': purchased ? 1 : 0,
    'purchased_at': purchasedAt?.toIso8601String(),
    'is_archived': archived ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };
}
