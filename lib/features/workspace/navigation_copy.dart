// Copy from mobile/src/localization/navigationLocale.js.
import '../../core/l10n/mk_locale.dart';

class NavigationCopy {
  final bool myanmar;
  const NavigationCopy(this.myanmar);
  String module(String id, String fallback) =>
      myanmar ? (_modules[id] ?? myanmarText(fallback)) : fallback;
  String tab(String id, String fallback) => myanmar
      ? switch (id) {
          'sell' => 'ရောင်း',
          'products' => 'ပစ္စည်း',
          'sales' => 'အရောင်း',
          'shop' => 'ဆိုင်',
          _ => module(id, fallback),
        }
      : fallback;
  String text(String key, String fallback) =>
      myanmar ? (_text[key] ?? fallback) : fallback;
  String role(String role) => text(role.toLowerCase(), role);
  static const _modules = {
    "shop": "ကျွန်ုပ်၏ဆိုင်",
    "sell": "ရောင်းရန်",
    "products": "ကုန်ပစ္စည်းများ",
    "purchases": "အဝယ်စာရင်း",
    "sales": "အရောင်းစာရင်း",
    "suppliers": "ပစ္စည်းသွင်းသူများ",
    "customers": "ဖောက်သည်များ",
    "expenses": "အသုံးစရိတ်များ",
    "transactions": "မှတ်တမ်းများ",
    "reports": "စာရင်းချုပ်",
    "billing": "ငွေပေးသွင်းမှု",
    "settings": "ဆက်တင်များ",
    "access": "ဝင်ရောက်ခွင့်",
  };
  static const _text = {
    "operations": "လုပ်ငန်းဆောင်ရွက်မှုများ",
    "tools": "အသုံးချကိရိယာများ",
    "contacts": "အဆက်အသွယ်များ",
    "finance": "ဘဏ္ဍာရေး",
    "administration": "စီမံခန့်ခွဲမှု",
    "workspace": "လုပ်ငန်းခွင်",
    "openNavigation": "လမ်းညွှန်မီနူး ဖွင့်ရန်",
    "closeNavigation": "လမ်းညွှန်မီနူး ပိတ်ရန်",
    "mainNavigation": "အဓိက လမ်းညွှန်မီနူး",
    "workspaceModules": "လုပ်ငန်းခွင် စာမျက်နှာများ",
    "noModules": "ဤအကောင့်အတွက် အသုံးပြုခွင့်ရှိသော စာမျက်နှာ မသတ်မှတ်ရသေးပါ။",
    "account": "အကောင့်",
    "teamMember": "ဝန်ထမ်း",
    "owner": "ပိုင်ရှင်",
    "staff": "ဝန်ထမ်း",
    "signOut": "ထွက်မည်",
    "signingOut": "ထွက်နေပါသည်…",
  };
}
