import 'package:material_ui/material_ui.dart';

import 'mk_icons.dart';
import 'icon_style.dart';

/// Map existing module and form identifiers to the shared icon family.
class MkReferenceIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const MkReferenceIcon(this.name, {super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    assert(MkIcons.named.containsKey(name), 'Missing icon for $name');
    return MkIcon(
      MkIcons.named[name] ?? MkIcons.info,
      size: size,
      color: color,
    );
  }
}
