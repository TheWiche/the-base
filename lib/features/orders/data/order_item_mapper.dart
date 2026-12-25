import '../domain/entities/order_item_entity.dart';
import 'models/order_item.dart';

extension OrderItemMapper on OrderItem {
  OrderItemEntity toEntity() => OrderItemEntity(
        id: id,
        tableSessionId: tableSessionId,
        productName: productName,
        productCatalogId: productCatalogId,
        price: price,
        quantity: quantity,
        category: category,
        orderedAt: orderedAt,
        deliveredAt: deliveredAt,
        status: status,
        isPaid: isPaid,
        paymentReceiptId: paymentReceiptId,
        note: note,
        menuCategory: menuCategory,
        subcategory: subcategory,
        toBar: toBar,
      );
}
