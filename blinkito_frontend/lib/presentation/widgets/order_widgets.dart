import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../core/theme/app_theme.dart';

/// Colour + icon per order status.
class StatusStyle {
  const StatusStyle(this.color, this.background, this.icon);
  final Color color;
  final Color background;
  final IconData icon;

  static StatusStyle of(String status) {
    switch (status) {
      case 'Order Placed':
        return const StatusStyle(AppColors.primary, AppColors.lilac, Icons.receipt_long_rounded);
      case 'Packing':
        return const StatusStyle(AppColors.warning, AppColors.warningBg, Icons.inventory_2_rounded);
      case 'Out for Delivery':
        return const StatusStyle(AppColors.discount, Color(0xFFDBEAFE), Icons.delivery_dining_rounded);
      case 'Delivered':
        return const StatusStyle(AppColors.success, AppColors.successBg, Icons.check_circle_rounded);
      case 'Cancelled':
        return const StatusStyle(AppColors.error, AppColors.errorBg, Icons.cancel_rounded);
      default:
        return const StatusStyle(AppColors.textSecondary, Color(0xFFF3F4F6), Icons.hourglass_top_rounded);
    }
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = StatusStyle.of(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: s.background, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(s.icon, size: 14, color: s.color),
          const SizedBox(width: 4),
          Text(status, style: TextStyle(color: s.color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Vertical live status steps: Order Placed -> Packing -> Out for Delivery -> Delivered.
class OrderStatusStepper extends StatelessWidget {
  const OrderStatusStepper({super.key, required this.currentStep});

  /// 0..3, or -1 when the order is cancelled / unpaid.
  final int currentStep;

  static const _subtitles = [
    'We have received your order',
    'Your items are being packed',
    'Our partner is on the way',
    'Enjoy your order!',
  ];

  @override
  Widget build(BuildContext context) {
    final steps = AppConstants.orderStatuses;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _StepRow(
            title: steps[i],
            subtitle: _subtitles[i],
            icon: StatusStyle.of(steps[i]).icon,
            done: i < currentStep || (i == currentStep && i == steps.length - 1),
            active: i == currentStep && i != steps.length - 1,
            isLast: i == steps.length - 1,
            lineDone: i < currentStep,
          ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.done,
    required this.active,
    required this.isLast,
    required this.lineDone,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool done;
  final bool active;
  final bool isLast;
  final bool lineDone;

  @override
  Widget build(BuildContext context) {
    final reached = done || active;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                active
                    ? _PulsingDot(icon: icon)
                    : AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done ? AppColors.primary : AppColors.lilac,
                        ),
                        child: Icon(
                          done ? Icons.check_rounded : icon,
                          size: 18,
                          color: done ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                if (!isLast)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: lineDone ? AppColors.primary : AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: isLast ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
                      color: reached ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.icon});
  final IconData icon;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.action,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.35 * (1 - _c.value) + 0.1),
              blurRadius: 4 + 10 * _c.value,
              spreadRadius: 2 + 4 * _c.value,
            ),
          ],
        ),
        child: child,
      ),
      child: Icon(widget.icon, size: 18, color: Colors.white),
    );
  }
}

/// Small green "LIVE" dot shown when the WebSocket is connected.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, required this.live});
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: live ? AppColors.success : AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          live ? 'LIVE' : 'Updating',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: live ? AppColors.success : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
