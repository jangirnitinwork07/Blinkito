import 'json_utils.dart';
import 'order_model.dart';
import 'product_model.dart';

class DashboardStats {
  const DashboardStats({
    required this.totalRevenue,
    required this.totalOrders,
    required this.activeProducts,
    required this.lowStockCount,
    required this.todaysOrders,
    required this.todaysRevenue,
    required this.pendingOrders,
    required this.ordersByStatus,
    required this.lowStockProducts,
    required this.recentOrders,
  });

  final double totalRevenue;
  final int totalOrders;
  final int activeProducts;
  final int lowStockCount;
  final int todaysOrders;
  final double todaysRevenue;
  final int pendingOrders;
  final Map<String, int> ordersByStatus;
  final List<ProductModel> lowStockProducts;
  final List<OrderModel> recentOrders;

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
        totalRevenue: toDouble(j['total_revenue']),
        totalOrders: toInt(j['total_orders']),
        activeProducts: toInt(j['active_products']),
        lowStockCount: toInt(j['low_stock_count']),
        todaysOrders: toInt(j['todays_orders']),
        todaysRevenue: toDouble(j['todays_revenue']),
        pendingOrders: toInt(j['pending_orders']),
        ordersByStatus: ((j['orders_by_status'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), toInt(v))),
        lowStockProducts: toList(j['low_stock_products'], ProductModel.fromJson),
        recentOrders: toList(j['recent_orders'], OrderModel.fromJson),
      );
}
