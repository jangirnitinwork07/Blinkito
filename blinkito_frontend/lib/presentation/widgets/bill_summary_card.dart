import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/bill_model.dart';
import 'common_widgets.dart';

/// Item total, delivery fee (free above threshold), handling charge, coupon, grand total.
class BillSummaryCard extends StatelessWidget {
  const BillSummaryCard({super.key, required this.bill, this.loading = false});

  final BillSummary bill;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('Bill details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              if (loading) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 12),
          BillRow(
            icon: Icons.receipt_long_outlined,
            label: 'Items total',
            value: Fmt.rupees(bill.itemTotal),
            strike: bill.mrpTotal > bill.itemTotal ? Fmt.rupees(bill.mrpTotal) : null,
          ),
          BillRow(
            icon: Icons.delivery_dining_outlined,
            label: 'Delivery charge',
            value: bill.isFreeDelivery ? 'FREE' : Fmt.rupees(bill.deliveryFee),
            strike: bill.isFreeDelivery ? '₹25' : null,
            valueColor: bill.isFreeDelivery ? AppColors.success : null,
          ),
          BillRow(
            icon: Icons.shopping_bag_outlined,
            label: 'Handling charge',
            value: Fmt.rupees(bill.handlingCharge),
          ),
          if (bill.discount > 0)
            BillRow(
              icon: Icons.local_offer_outlined,
              label: 'Coupon (${bill.couponCode ?? ''})',
              value: '- ${Fmt.rupees(bill.discount)}',
              valueColor: AppColors.success,
            ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
          Row(
            children: [
              const Text('Grand total', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(Fmt.rupees(bill.grandTotal), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          if (bill.totalSavings > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.successBg,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'You are saving ${Fmt.rupees(bill.totalSavings)} on this order 🎉',
                style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class BillRow extends StatelessWidget {
  const BillRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.strike,
    this.valueColor,
  });

  final IconData? icon;
  final String label;
  final String value;
  final String? strike;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5))),
          if (strike != null) ...[
            Text(
              strike!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            value,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: valueColor),
          ),
        ],
      ),
    );
  }
}
