import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';

/// Keep the renewal thresholds in sync with SubscriptionService.lifecycleNotice.
class SubscriptionBanner extends StatelessWidget {
  final Map subscription;
  final bool myanmar;
  final VoidCallback? onBilling;
  const SubscriptionBanner({
    super.key,
    required this.subscription,
    required this.myanmar,
    this.onBilling,
  });

  @override
  Widget build(BuildContext context) {
    final notice = subscription['lifecycle_notice'];
    final trial = subscription['access_type'] == 'trial';
    final expired =
        subscription['is_valid'] == false &&
        subscription['reason'] == 'expired';
    final days =
        subscription['days_remaining'] ??
        (notice is Map ? notice['days_remaining'] : null);
    final cancelled = subscription['reason'] == 'cancelled';
    if (!expired &&
        !cancelled &&
        (subscription['is_valid'] != true ||
            (!trial && subscription['access_type'] != 'paid') ||
            days is! int ||
            days < 0 ||
            days > (trial ? 14 : 7))) {
      return const SizedBox.shrink();
    }
    final urgent = expired || cancelled || days <= 3;
    final palette = MkTokens.of(context)
        .tone(context, urgent ? MkTone.danger : MkTone.warning);
    final subject = myanmar
        ? (trial ? 'အခမဲ့စမ်းသုံးကာလ' : 'သက်တမ်း')
        : (trial ? 'Free trial' : 'Plan');
    final label = cancelled
        ? (myanmar ? 'အစီအစဉ် ရပ်ဆိုင်းထားသည်' : 'Plan suspended')
        : expired
        ? (myanmar ? '$subject ကုန်ပါပြီ' : '$subject expired')
        : myanmar
        ? '$subject · $days ရက်ကျန်'
        : "$subject · $days ${days == 1 ? 'day' : 'days'} left";
    final action = context.tr('Plan details');
    final style = Theme.of(context).textTheme.labelMedium!
        .copyWith(color: palette.foreground, fontWeight: FontWeight.w600);
    final compact =
        MediaQuery.sizeOf(context).width <
        (myanmar ? 350 : 290) * MediaQuery.textScalerOf(context).scale(12) / 12;
    return Material(
      key: const ValueKey('subscription-banner'),
      color: palette.background,
      child: Semantics(
        button: onBilling != null,
        label: onBilling != null && compact ? action : null,
        child: InkWell(
          onTap: onBilling,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MkSpace.pageEdge,
                vertical: MkSpace.xs,
              ),
              child: Row(
                children: [
                  MkIcon(
                    urgent ? MkIcons.error : MkIcons.clock,
                    size: 16,
                    color: palette.foreground,
                  ),
                  const SizedBox(width: MkSpace.sm),
                  Expanded(child: Text(label, style: style)),
                  if (onBilling != null) ...[
                    const SizedBox(width: MkSpace.sm),
                    if (!compact)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .36,
                        ),
                        child: Text(
                          action,
                          textAlign: TextAlign.end,
                          style: style.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    MkIcon(
                      MkIcons.chevronRight,
                      size: 16,
                      color: palette.foreground,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
