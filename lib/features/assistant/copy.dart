part of 'assistant.dart';

// Matching mobile/src/ai/app-pages.json. Only implemented Flutter routes are offered.
const _screens = <String, (String, bool, String?)>{
  "settings": ("/settings", false, null),
  "products": ("/products", false, null),
  "purchases": ("/purchases", false, null),
  "sell": ("/sell", false, null),
  "sales": ("/sales", false, null),
  "customers": ("/customers", false, null),
  "suppliers": ("/suppliers", false, null),
  "expenses": ("/expenses", false, null),
  "reports": ("/reports", false, null),
  "billing": ("/billing", true, null),
  "transactions": ("/transactions", false, null),
  "products_new": ("/products/new", false, "products.create"),
  "customers_new": ("/customers/new", false, "customers.create"),
  "suppliers_new": ("/suppliers/new", false, "suppliers.create"),
  "purchases_new": ("/purchases/new", false, "purchases.create"),
  "expenses_new": ("/expenses/new", false, "expenses.create"),
  "settings_shop": ("/settings/shop", true, null),
  "settings_receipt": ("/settings/receipt", false, null),
  "settings_barcode": ("/settings/barcode", false, null),
  "settings_printer": ("/settings/printer", false, null),
  "settings_payments": ("/settings/payments", true, null),
  "settings_prices": ("/settings/prices", true, null),
  "settings_language": ("/settings/language", true, null),
  "settings_timezone": ("/settings/timezone", true, null),
  "settings_account": ("/settings/account", false, null),
  "settings_security": ("/settings/security", true, null),
};
const titles = {
  'manage_sales_ai_telegram_settings': 'Sales AI Telegram settings',
  'manage_sales_ai_telegram_groups': 'Sales AI Telegram groups',
  'manage_sales_ai_settings': 'Sales AI configuration',
  'manage_sales_ai_tools': 'Sales AI tool permissions',
  'manage_sales_ai_policies': 'Sales AI sales policies',
  'manage_sales_ai_handover': 'Sales AI conversation handover',
  'manage_sales_ai_topups': 'Cancel Sales AI top-up',
  'manage_sales': 'Sales',
  'manage_purchases': 'Purchases',
  'manage_account_payments': 'Account payments',
  'manage_inventory': 'Stock adjustment',
  'manage_business_records': 'Archive or delete records',
  'manage_business_timezone': 'Business time zone',
  'manage_shop_settings': 'Shop settings',
  'manage_shop_contacts': 'Shop contacts',
  'manage_shop_delivery_zones': 'Delivery zones',
  'manage_shop_payment_methods': 'Shop receiving methods',
  'manage_shop_catalog': 'Online catalog',
  'manage_shop_orders': 'Online order',
  'manage_shop_promotions': 'Shop promotions',
  'manage_shop_customers': 'Shop customer',
  'manage_shop_reviews': 'Shop review reply',
  'manage_price_types': 'Price types and rules',
  'create_purchase_draft': 'Invoice purchase draft',
  'manage_app_settings': 'App settings',
  'create_product': 'Add product',
  'update_product': 'Update product',
  'update_product_prices': 'Update product prices',
  'execute_product_import': 'Import products',
  'create_customer': 'Add customer',
  'update_customer': 'Update customer',
  'create_supplier': 'Add supplier',
  'update_supplier': 'Update supplier',
  'create_expense': 'Record expense',
  'update_expense': 'Update expense',
};

class _Introduction extends StatelessWidget {
  final AssistantController c;
  final ValueChanged<String> ask;
  const _Introduction(this.c, this.ask);
  @override
  Widget build(BuildContext context) {
    final my = c.my, owner = c.owner;
    final colors = Theme.of(context).colorScheme;

    final prompts = owner
        ? [
            (
              MkIcons.chartLineUp,
              my ? 'ဒီနေ့ အရောင်း' : 'Today’s sales',
              my
                  ? 'ဒီနေ့ အရောင်းအခြေအနေကို အကျဉ်းချုပ်ပြပါ။'
                  : 'Summarize today’s sales.',
            ),
            (
              MkIcons.product,
              my ? 'လက်ကျန်နည်းသော ပစ္စည်းများ' : 'Low stock',
              my
                  ? 'လက်ကျန်နည်းနေတဲ့ ပစ္စည်းတွေကို ပြပါ။'
                  : 'Which products are running low?',
            ),
            (
              MkIcons.reports,
              my ? 'ဒီလ အမြတ်' : 'Monthly profit',
              my
                  ? 'ဒီလ အမြတ်အစွန်း ဘယ်လောက်ရှိလဲ။'
                  : 'How much profit did we make this month?',
            ),
            (
              MkIcons.star,
              my ? 'အရောင်းရဆုံး ပစ္စည်းများ' : 'Best sellers',
              my
                  ? 'ဒီလ အရောင်းရဆုံး ပစ္စည်းတွေကို ပြပါ။'
                  : 'Show my best-selling products this month.',
            ),
          ]
        : [
            (
              MkIcons.sell,
              my ? 'အရောင်းပြုလုပ်နည်း' : 'Make a sale',
              my ? 'အရောင်းဘယ်လိုလုပ်ရမလဲ။' : 'How do I make a sale?',
            ),
            (
              MkIcons.product,
              my ? 'ပစ္စည်းရှာနည်း' : 'Find a product',
              my ? 'ပစ္စည်း ဘယ်လိုရှာရမလဲ။' : 'How do I find a product?',
            ),
            (
              MkIcons.history,
              my ? 'ဘောက်ချာပြန်ရှာနည်း' : 'Find a receipt',
              my ? 'ဘောက်ချာ ပြန်ရှာနည်း ပြောပါ။' : 'How do I find a receipt?',
            ),
            (
              MkIcons.headset,
              my ? 'အကူအညီ' : 'Get help',
              my ? 'အကူအညီ ဘယ်လိုရနိုင်မလဲ။' : 'How do I contact support?',
            ),
          ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          children: [
            SizedBox(
              height: (MediaQuery.sizeOf(context).height * .08)
                  .clamp(24, 82)
                  .toDouble(),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .74, end: 1),
              curve: Curves.easeOutBack,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: const _WyneMark(size: 64),
            ),
            const SizedBox(height: 22),
            Text(
              my ? 'မင်္ဂလာပါ၊ ${c.name} ပါ' : 'Hi, I’m ${c.name}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              my ? 'ဒီနေ့ ဘာကူညီပေးရမလဲ။' : 'How can I help today?',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 26),
            LayoutBuilder(
              builder: (context, box) {
                final wide =
                    box.maxWidth >= 320 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 18;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (icon, title, prompt) in prompts)
                      SizedBox(
                        width: wide ? (box.maxWidth - 10) / 2 : box.maxWidth,
                        child: Material(
                          color: Color.alphaBlend(
                            colors.primary.withValues(alpha: .055),
                            colors.surface,
                          ),
                          borderRadius: BorderRadius.circular(
                            wide ? MkRadius.card : 18,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap:
                                !c.writable ||
                                    c.paging ||
                                    c.file != null ||
                                    c.draft.trim().isNotEmpty
                                ? null
                                : () => ask(prompt),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MkIcon(icon, size: 22, color: colors.primary),
                                  const SizedBox(height: 10),
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              owner
                  ? (my
                        ? 'လုပ်ငန်းဒေတာကို ဆိုင်ရှင်သာ ကြည့်နိုင်သည်။ ပြောင်းလဲမှုများကို အရင်စစ်ဆေးအတည်ပြုပါ။'
                        : 'Only owners can see business data. You review changes before they’re saved.')
                  : (my
                        ? 'ခွင့်ပြုထားသော စာမျက်နှာများအတွက် အကူအညီတောင်းနိုင်ပါတယ်။'
                        : 'Ask for help with pages you can access.'),
              textAlign: TextAlign.center,
              style: MkTypography.caption.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
