import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';

/// Categories are merchant-entered. Unknown names keep a stable category tint.
abstract final class ProductArt {
  static final _groups = <RegExp, IconData>{
    RegExp('auto|motor|spare|engine|vehicle|ကား|ဆိုင်ကယ်|စက်ပစ္စည်း'):
        MkIcons.settings,
    RegExp('phone|mobile|tablet|ဖုန်း'): MkIcons.deviceMobile,
    RegExp('electric|cable|battery|charger|လျှပ်စစ်|ဘက်ထရီ'): MkIcons.lightning,
    RegExp(
      'grocery|groceries|food|drink|snack|fruit|bakery|စား|သောက်|မုန့်|သစ်သီး',
    ): MkIcons.basket,
    RegExp('clothing|apparel|fashion|shoes|shirt|အဝတ်|အထည်|ဖိနပ်'):
        MkIcons.shoppingBag,
    RegExp('book|stationery|စာအုပ်|စာရေး'): MkIcons.bookOpen,
    RegExp('furniture|home|kitchen|အိမ်'): MkIcons.house,
    RegExp('gift|toy|လက်ဆောင်|ကစားစရာ'): MkIcons.gift,
    RegExp('medicine|pharma|health|ဆေး'): MkIcons.shieldCheck,
    RegExp('coffee|tea shop|cafe|ကော်ဖီ'): MkIcons.shop,
    RegExp('beauty|cosmetic|အလှ'): MkIcons.sparkle,
  };

  static IconData icon(String category) {
    for (final entry in _groups.entries) {
      if (entry.key.hasMatch(category)) return entry.value;
    }
    return MkIcons.product;
  }

  static Color ink(ColorScheme colors, String category) {
    if (category.isEmpty) return colors.onSurfaceVariant;
    final index = category.codeUnits.fold(0, (v, c) => (v * 31 + c) % 5);
    final seed = [
      colors.primary,
      const Color(0xff376997),
      const Color(0xff74609c),
      const Color(0xff936135),
      const Color(0xff286c72),
    ][index];
    return colors.brightness == Brightness.dark
        ? Color.lerp(seed, Colors.white, .45)!
        : seed;
  }
}
