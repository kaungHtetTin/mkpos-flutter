import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// MKPOS destinations and Phosphor utility icons (see assets/navigation/LICENSE.txt).
enum MkNavGlyph {
  sell('shopping-cart-simple'),
  products('package'),
  sales('receipt'),
  shop('storefront'),
  reports('chart-bar'),
  chat('chat-circle-dots-medium'),
  cart('shopping-cart-simple-medium'),
  importFile('upload-simple-medium'),
  transfers('arrows-down-up-medium'),
  printer('printer-medium'),
  history('clock-counter-clockwise-medium'),
  compose('pencil-simple-medium'),
  delete('trash-medium'),
  refresh('arrow-clockwise-medium'),
  filter('funnel-medium'),
  invoices('cloud-slash-medium'),
  settings('sliders-horizontal-medium'),
  export('download-simple-medium'),
  back('caret-left-medium'),
  menu('dots-three-vertical-medium'),
  attach('paperclip-medium'),
  send('paper-plane-tilt-medium'),
  add('plus-medium'),
  shareProduct('package-medium'),
  jumpDown('arrow-down-medium'),
  offline('cloud-slash'),
  barcodes('label-printer'),
  assistant('wyne-wyne');

  const MkNavGlyph(this.asset);
  final String asset;

  static MkNavGlyph destination(String id) => switch (id) {
    'sell' => sell,
    'products' => products,
    'sales' => sales,
    'shop' => shop,
    'reports' => reports,
    _ => throw ArgumentError.value(id, 'id'),
  };
}

class MkNavigationIcon extends StatelessWidget {
  const MkNavigationIcon(
    this.glyph, {
    super.key,
    this.selected = false,
    this.color,
    this.size,
  });
  final MkNavGlyph glyph;
  final bool selected;
  final Color? color;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (glyph == MkNavGlyph.assistant && size == null) {
      return Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
        alignment: Alignment.center,
        child: SvgPicture.asset(
          'assets/navigation/wyne-wyne.svg',
          width: 23,
          height: 23,
          excludeFromSemantics: true,
          theme: SvgTheme(currentColor: colors.onPrimaryContainer),
        ),
      );
    }
    final extent =
        size ??
        switch (glyph) {
          MkNavGlyph.back => 23.0,
          MkNavGlyph.cart => 26.0,
          MkNavGlyph.menu || MkNavGlyph.chat => 25.0,
          MkNavGlyph.products || MkNavGlyph.sell => 25.0,
          _ => 24.0,
        };
    final file = glyph == MkNavGlyph.cart && selected
        ? 'shopping-cart-simple-fill'
        : glyph.asset + (selected ? '-fill' : '');
    return SvgPicture.asset(
      'assets/navigation/$file.svg',
      width: extent,
      height: extent,
      excludeFromSemantics: true,
      matchTextDirection: glyph == MkNavGlyph.back,
      colorFilter: ColorFilter.mode(
        color ?? IconTheme.of(context).color ?? colors.onSurfaceVariant,
        BlendMode.srcIn,
      ),
    );
  }
}
