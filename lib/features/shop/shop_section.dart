// Labels, order and access rules follow mobile/src/shop/ShopScreen.jsx and shopUtils.js.
enum ShopGroup {
  operations("Operations", "လုပ်ငန်းဆောင်ရွက်မှုများ"),
  catalog("Catalog", "ကုန်ပစ္စည်းစာရင်း"),
  configuration("Configuration", "ပြင်ဆင်သတ်မှတ်မှု");

  const ShopGroup(this.label, this.burmese);
  final String label, burmese;
}

enum ShopSection {
  orders(
    ShopGroup.operations,
    "orders",
    "ecommerce_orders",
    "shopping-bag",
    "Orders",
    "အော်ဒါများ",
    "Payments, requests and fulfillment",
    "ပေးချေမှု၊ တောင်းဆိုမှုနှင့် အော်ဒါပို့ဆောင်မှု",
  ),
  customers(
    ShopGroup.operations,
    "customers",
    "ecommerce_orders",
    "users",
    "Customers",
    "ဖောက်သည်များ",
    "Shop purchases and customer accounts",
    "ဆိုင်ဝယ်ယူမှုနှင့် ဖောက်သည်အကောင့်များ",
  ),
  chat(
    ShopGroup.operations,
    "chat",
    "ecommerce_orders",
    "message-circle",
    "Chat",
    "စကားပြောခန်း",
    "Customer conversations and product sharing",
    "ဖောက်သည် စကားပြောခန်းနှင့် ကုန်ပစ္စည်းမျှဝေမှု",
  ),
  reviews(
    ShopGroup.operations,
    "reviews",
    "ecommerce_orders",
    "star",
    "Reviews",
    "သုံးသပ်ချက်များ",
    "Shop and product ratings and replies",
    "ဆိုင်နှင့် ကုန်ပစ္စည်းသုံးသပ်ချက်၊ ပြန်စာများ",
  ),
  report(
    ShopGroup.operations,
    "report",
    "ecommerce_orders",
    "chart-column",
    "Report",
    "အစီရင်ခံစာ",
    "Sales, payments and customer performance",
    "အရောင်း၊ ပေးချေမှုနှင့် ဖောက်သည်စာရင်း",
  ),
  catalog(
    ShopGroup.catalog,
    "catalog",
    "publications.view",
    "package",
    "Publication",
    "အွန်လိုင်းတင်ခြင်း",
    "Publish products and online prices",
    "ကုန်ပစ္စည်းနှင့် အွန်လိုင်းဈေးနှုန်းများ တင်မည်",
  ),
  promotions(
    ShopGroup.catalog,
    "promotions",
    "promotions.view",
    "tag",
    "Promotions",
    "အရောင်းမြှင့်တင်မှုများ",
    "Coupons and product flash sales",
    "ကူပွန်နှင့် အချိန်တိုကုန်ပစ္စည်းလျှော့ဈေးများ",
  ),
  contacts(
    ShopGroup.catalog,
    "contacts",
    "shop_contacts.view",
    "phone",
    "Contacts",
    "ဆက်သွယ်ရန်",
    "Public phone, email and social links",
    "အများမြင်နိုင်သော ဖုန်း၊ အီးမေးလ်နှင့် လူမှုကွန်ရက်",
  ),
  delivery(
    ShopGroup.configuration,
    "delivery",
    "delivery_zones.view",
    "truck",
    "Delivery zones",
    "ပို့ဆောင်ရေး နယ်မြေများ",
    "Delivery areas and fees",
    "ပို့ဆောင်ရေး နယ်မြေများနှင့် အခကြေးငွေ",
  ),
  methods(
    ShopGroup.configuration,
    "methods",
    "shop_payment_methods.view",
    "credit-card",
    "Payment methods",
    "ငွေပေးချေမှု နည်းလမ်းများ",
    "Receiving accounts and manual payments",
    "ငွေလက်ခံအကောင့်နှင့် ကိုယ်တိုင်စစ်ဆေးမှု",
  ),
  storefront(
    ShopGroup.configuration,
    "storefront",
    "shop_settings.view",
    "store",
    "Storefront",
    "အွန်လိုင်းဆိုင်",
    "Shop details, hours and publication",
    "ဆိုင်အချက်အလက်၊ ဖွင့်ချိန်နှင့် အွန်လိုင်းတင်ခြင်း",
  ),
  fulfillment(
    ShopGroup.configuration,
    "fulfillment",
    "shop_settings.view",
    "map-pin",
    "Fulfillment",
    "ပစ္စည်း လက်ခံမှု",
    "Pickup location and instructions",
    "လာယူရန် တည်နေရာနှင့် လမ်းညွှန်ချက်",
  ),
  cover(
    ShopGroup.configuration,
    "cover",
    "shop_settings.view",
    "image",
    "Cover photo",
    "ဆိုင်မျက်နှာဖုံးပုံ",
    "Storefront cover image",
    "အွန်လိုင်းဆိုင် မျက်နှာဖုံးပုံ",
  ),
  salesAi(
    ShopGroup.configuration,
    "sales-ai",
    "owner",
    "message-circle",
    "Sales AI",
    "အရောင်း AI",
    "Representative and MMK credit",
    "အရောင်းကိုယ်စားလှယ်နှင့် ကျပ်ငွေလက်ကျန်",
  ),
  logo(
    ShopGroup.configuration,
    "logo",
    "owner",
    "image-plus",
    "Business logo",
    "လုပ်ငန်းလိုဂို",
    "Shared business logo image",
    "လုပ်ငန်းလိုဂိုပုံ",
  ),
  location(
    ShopGroup.configuration,
    "location",
    "owner",
    "map-pin",
    "Shop location",
    "ဆိုင်တည်နေရာ",
    "Update the public location",
    "အများမြင်နိုင်သော တည်နေရာ ပြင်မည်",
  );

  const ShopSection(
    this.group,
    this.id,
    this.permission,
    this.icon,
    this.label,
    this.burmese,
    this.description,
    this.burmeseDescription,
  );
  final ShopGroup group;
  final String id,
      permission,
      icon,
      label,
      burmese,
      description,
      burmeseDescription;
  String get path => '/shop/$id';
  String title(bool myanmar) => myanmar ? burmese : label;
  static ShopSection? fromPath(String path) => orderPath.hasMatch(path)
      ? ShopSection.orders
      : RegExp(r'^/shop/reviews/[1-9]\d*/edit$').hasMatch(path)
      ? ShopSection.reviews
      : RegExp(r'^/shop/catalog/[1-9]\d*/edit$').hasMatch(path)
      ? ShopSection.catalog
      : RegExp(r'^/shop/contacts/(?:new|[1-9]\d*/edit)$').hasMatch(path)
      ? ShopSection.contacts
      : RegExp(
          r'^/shop/promotions/(?:new/(?:coupon|flash_sale)|[1-9]\d*/edit)$',
        ).hasMatch(path)
      ? ShopSection.promotions
      : RegExp(r'^/shop/(delivery|methods)/(?:new|[A-Za-z0-9_-]+/edit)$')
            .hasMatch(path)
      ? (path.startsWith('/shop/delivery/')
            ? ShopSection.delivery
            : ShopSection.methods)
      : RegExp(
          r'^/shop/sales-ai/(?:configure|wallet|topups(?:/[1-9]\d*)?|telegram(?:/groups/(?:new|[1-9]\d*))?)$',
        ).hasMatch(path)
      ? ShopSection.salesAi
      : customerPath.hasMatch(path)
      ? ShopSection.customers
      : values.where((s) => s.path == path).firstOrNull;
  static final customerPath = RegExp(
    r'^/shop/customers/(?:account(?::|%3[Aa])[1-9]\d*|guest(?::|%3[Aa])[0-9a-f]{64})(?:/action/(?:block|credit)|/chat/[a-fA-F0-9-]{36})?$',
  );
  static final orderPath = RegExp(
    r'^/shop/orders/[1-9]\d*(?:/customer|/action/(?:accepted|packing|ready_for_pickup|dispatched|completed|return_pending|cancelled|reopen|confirm|reject|refund)|/requests/[1-9]\d*/review)?$',
  );
}
