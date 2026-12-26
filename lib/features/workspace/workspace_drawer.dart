import 'dart:async';

import 'package:go_router/go_router.dart';

import 'dart:convert';

import '../auth/privacy.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/mkpos_mark.g.dart';
import '../../core/ui/reference_icon.dart';
import '../../core/theme/navigation_theme.dart';
import 'workspace_controller.dart';
import 'workspace_modules.dart';
import 'navigation_copy.dart';

class WorkspaceDrawer extends StatefulWidget {
  final WorkspaceController workspace;
  final String activeId;
  final ValueChanged<WorkspaceModule> onNavigate;
  final VoidCallback? onClose;
  final double? sidebarWidth;
  const WorkspaceDrawer({
    super.key,
    required this.workspace,
    required this.activeId,
    required this.onNavigate,
    this.onClose,
    this.sidebarWidth,
  }) : assert((onClose == null) != (sidebarWidth == null));
  @override
  State<WorkspaceDrawer> createState() => _WorkspaceDrawerState();
}

class _WorkspaceDrawerState extends State<WorkspaceDrawer> {
  bool _leaving = false;
  Future<void> _logout() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await widget.workspace.auth.signOut();
    if (mounted) {
      setState(() => _leaving = false);
      final error = widget.workspace.auth.error;
      if (error != null) showMkSnackBar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace,
        auth = workspace.auth,
        session = auth.session;
    if (session == null) return const SizedBox.shrink();
    final theme = Theme.of(context),
        colors = theme.colorScheme,
        t = NavigationCopy(auth.myanmar);
    final modules = {for (final module in workspace.modules) module.id: module};
    final sections = {
      for (final section in WorkspaceModules.sections.entries)
        section.key: [for (final id in section.value) ?modules[id]],
      'Tools': WorkspaceModules.drawerLinks
          .where(
            (m) => m == WorkspaceModules.tutorials
                ? !auth.offline
                : workspace.allowed(m.path),
          )
          .toList(),
    };
    final initials = session.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s.characters.first)
        .join()
        .toUpperCase();
    final fallback = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          initials,
          style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onPrimaryContainer,
          ),
        ),
      ),
    );
    Widget avatar = fallback;
    final logo = workspace.logo;
    if (logo.startsWith('data:image/') && logo.contains(';base64,')) {
      try {
        avatar = Image.memory(
          base64Decode(logo.split(',').last),
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => fallback,
        );
      } on FormatException {
        // Optional business logos may be malformed.
      }
    }
    final pinned = widget.sidebarWidth != null;
    final width =
        widget.sidebarWidth ??
        MkNavigationStyle.drawerWidth(MediaQuery.sizeOf(context).width);
    final brand = _DrawerBrand(
      businessName: session.businessName,
      closeLabel: t.text('closeNavigation', 'Close navigation'),
      onClose: widget.onClose,
    );
    final footer = Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        14,
        0,
        14,
        math.max(6, MediaQuery.viewPaddingOf(context).bottom),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MkReferenceIcon('globe-2', color: colors.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        auth.myanmar ? 'ဘာသာစကား' : 'Language',
                        style: const TextStyle(fontSize: 12, height: 1.8),
                      ),
                    ),
                  ],
                ),
                Semantics(
                  toggled: auth.myanmar,
                  label: 'English / မြန်မာ',
                  child: TextButton(
                    onPressed: auth.toggleLanguage,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, AppLayout.touchTarget),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        for (final lang in ['EN', 'မြန်မာ'])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (lang == 'EN') != auth.myanmar
                                  ? AppTheme.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                MkRadius.small,
                              ),
                            ),
                            child: Text(
                              lang,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.8,
                                color: (lang == 'EN') != auth.myanmar
                                    ? Colors.white
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: MkSpace.sm),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(MkRadius.control),
                      color: colors.primaryContainer,
                    ),
                    child: avatar,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: session.name,
                        child: Text(
                          session.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: MkNavigationStyle.account,
                        ),
                      ),
                      Text(
                        t.role(session.role),
                        style: MkNavigationStyle.role.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          MkButton(
            label: t.text('signOut', 'Sign out'),
            busyLabel: t.text('signingOut', 'Signing out\u2026'),
            literal: true,
            singleLine: true,
            busy: _leaving,
            icon: MkIcons.signOut,
            variant: MkButtonVariant.dangerGhost,
            onPressed: _logout,
          ),
        ],
      ),
    );
    final label = t.text('mainNavigation', 'Main navigation');
    final content = LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * .34),
            child: SingleChildScrollView(child: brand),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: const PageStorageKey('drawer-scroll'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!auth.offline)
                    ListTile(
                      dense: true,
                      leading: const MkIcon(MkIcons.search),
                      title: const MkLabel('Search everywhere'),
                      onTap: () async {
                        final router = GoRouter.of(context);
                        final w = widget.workspace, identity = w.identity;
                        final destination = await showMkSheet<String>(
                          context,
                          title: 'Search everywhere',
                          child: _GlobalLookup(w),
                        );
                        if (mounted &&
                            destination != null &&
                            identity == w.identity &&
                            w.allowed(destination)) {
                          widget.onClose?.call();
                          router.push(destination);
                        }
                      },
                    ),
                  for (final section in sections.entries)
                    if (section.value.isNotEmpty)
                      Container(
                        margin: EdgeInsets.only(
                          top: section.key == 'Operations' ? 0 : 10,
                        ),
                        padding: EdgeInsets.only(
                          top: section.key == 'Operations' ? 0 : 10,
                        ),
                        decoration: BoxDecoration(
                          border: section.key == 'Operations'
                              ? null
                              : Border(
                                  top: BorderSide(color: colors.outlineVariant),
                                ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 0, 8, 7),
                              child: Text(
                                t.text(
                                  section.key.toLowerCase(),
                                  section.key.toUpperCase(),
                                ),
                                style: MkNavigationStyle.heading.copyWith(
                                  color: colors.onSurfaceVariant,
                                  letterSpacing: auth.myanmar ? 0 : 1.25,
                                ),
                              ),
                            ),
                            for (final module in section.value)
                              _DrawerLink(
                                module: module,
                                label: auth.offline && module.id == 'settings'
                                    ? 'Printer'
                                    : t.module(
                                        module.id,
                                        module.id == 'offline' && auth.myanmar
                                            ? 'အော့ဖ်လိုင်းပြေစာများ'
                                            : module.id == 'tutorials' &&
                                                  auth.myanmar
                                            ? 'သင်ခန်းစာများ'
                                            : module.label,
                                      ),
                                active: widget.activeId == module.id,
                                myanmar: auth.myanmar,
                                onTap: () => widget.onNavigate(module),
                              ),
                          ],
                        ),
                      ),
                  _DrawerLink(
                    module: const WorkspaceModule(
                      'privacy',
                      'Privacy Policy',
                      '',
                      'shield-check',
                      '',
                    ),
                    label: context.tr('Privacy Policy'),
                    active: false,
                    myanmar: auth.myanmar,
                    onTap: () => openPrivacy(context, workspace),
                  ),
                ],
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * .44),
            child: SingleChildScrollView(child: footer),
          ),
        ],
      ),
    );
    if (!pinned) {
      return Drawer(width: width, semanticLabel: label, child: content);
    }
    return Semantics(
      container: true,
      label: label,
      child: Material(
        color: colors.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: colors.outlineVariant)),
          ),
          child: PrimaryScrollController.none(child: content),
        ),
      ),
    );
  }
}

class WorkspaceRail extends StatelessWidget {
  final WorkspaceController workspace;
  final String activeId;
  final ValueChanged<WorkspaceModule> onNavigate;
  final VoidCallback expand;
  const WorkspaceRail({
    super.key,
    required this.workspace,
    required this.activeId,
    required this.onNavigate,
    required this.expand,
  });
  @override
  Widget build(BuildContext context) {
    final t = NavigationCopy(workspace.auth.myanmar);
    final allowed = {for (final m in workspace.modules) m.id: m};
    final entries = [
      for (final section in WorkspaceModules.sections.values)
        for (final id in section) ?allowed[id],
      for (final m in WorkspaceModules.drawerLinks)
        if (m == WorkspaceModules.tutorials
            ? !workspace.auth.offline
            : workspace.allowed(m.path))
          m,
    ];
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        left: false,
        child: Column(
          children: [
            IconButton(
              tooltip: 'Expand sidebar',
              onPressed: expand,
              icon: const MkNavigationIcon(MkNavGlyph.menu),
            ),
            Expanded(
              child: ListView(
                primary: false,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                children: [
                  for (final m in entries)
                    Tooltip(
                      message: t.module(m.id, m.label),
                      child: _DrawerLink(
                        module: m,
                        label: t.module(m.id, m.label),
                        active: m.id == activeId,
                        myanmar: workspace.auth.myanmar,
                        onTap: () => onNavigate(m),
                        compact: true,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerLink extends StatelessWidget {
  final bool compact;
  final WorkspaceModule module;
  final String label;
  final bool active, myanmar;
  final VoidCallback onTap;
  const _DrawerLink({
    this.compact = false,
    required this.module,
    required this.label,
    required this.active,
    required this.myanmar,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = active
        ? colors.onPrimaryContainer
        : MkIconStyle.neutral(colors);
    final custom = switch (module.id) {
      'sell' ||
      'products' ||
      'sales' ||
      'shop' ||
      'reports' => MkNavGlyph.destination(module.id),
      'barcodes' => MkNavGlyph.barcodes,
      'offline' => MkNavGlyph.offline,
      'assistant' => MkNavGlyph.assistant,
      _ => null,
    };
    return Semantics(
      selected: active,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: active ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(MkRadius.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('drawer-${module.id}'),
          onTap: onTap,
          child: compact
              ? SizedBox(
                  height: 48,
                  child: Center(
                    child: custom != null
                        ? MkNavigationIcon(custom, color: ink, size: 22)
                        : MkReferenceIcon(module.icon, size: 22, color: ink),
                  ),
                )
              : Stack(
                  children: [
                    if (active)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: 4,
                        child: ColoredBox(color: AppTheme.primary),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            height: 26,
                            child: Center(
                              child: custom != null
                                  ? MkNavigationIcon(
                                      custom,
                                      color: ink,
                                      size: 22,
                                    )
                                  : MkReferenceIcon(
                                      module.icon,
                                      size: 22,
                                      color: ink,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              label,
                              style: MkNavigationStyle.module.copyWith(
                                color: active ? ink : colors.onSurface,
                                fontSize: myanmar ? 13 : 14,
                                height: myanmar ? 1.95 : 1.8,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _GlobalLookup extends StatefulWidget {
  const _GlobalLookup(this.w);
  final WorkspaceController w;
  @override
  State<_GlobalLookup> createState() => _GlobalLookupState();
}

class _GlobalLookupState extends State<_GlobalLookup> {
  static const groups = {
    'products': 'Products',
    'customers': 'Customers',
    'suppliers': 'Suppliers',
    'sales': 'Sales',
    'purchases': 'Purchases',
    'shop/orders': 'Orders',
  };
  final results = <String, List<Map>>{};
  final more = <String>{}, loading = <String>{}, errors = <String>{};
  Timer? timer;
  int version = 0;
  String query = '';
  late final identity = widget.w.identity;
  void search(String value) {
    timer?.cancel();
    version++;
    setState(() {
      query = value.trim();
      results.clear();
      more.clear();
      errors.clear();
      loading.clear();
    });
    if (query.isEmpty) return;
    timer = Timer(const Duration(milliseconds: 350), () {
      for (final k in groups.keys) {
        if (widget.w.allowed('/$k')) load(k);
      }
    });
  }

  Future<void> load(String key) async {
    final ticket = version, w = widget.w;
    if (loading.contains(key) ||
        identity != w.identity ||
        !w.allowed('/$key')) {
      return;
    }
    setState(() {
      loading.add(key);
      errors.remove(key);
    });
    try {
      final path = key == 'shop/orders' ? 'shop-admin/orders' : key;
      final rows = results[key] ?? <Map>[];
      final params = Uri(
        queryParameters: {'q': query, 'offset': '${rows.length}', 'limit': '5'},
      );
      final page = await w.auth.api.request('/$path?${params.query}');
      if (!mounted ||
          ticket != version ||
          identity != w.identity ||
          !w.allowed('/$key')) {
        return;
      }
      if (page is! Map) throw StateError('Unavailable');
      final batch = (page['items'] as List).cast<Map>();
      results[key] = [...rows, ...batch];
      if (batch.isNotEmpty && (page['total'] ?? 0) > results[key]!.length) {
        more.add(key);
      } else {
        more.remove(key);
      }
    } catch (_) {
      if (mounted && ticket == version) errors.add(key);
    } finally {
      if (mounted && ticket == version) setState(() => loading.remove(key));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TextField(
        autofocus: true,
        decoration: InputDecoration(
          hintText: context.tr('Name, barcode or invoice number'),
        ),
        onChanged: search,
        textInputAction: TextInputAction.search,
      ),
      if (loading.isNotEmpty) const MkLoadingState(),
      if (query.isNotEmpty &&
          results.isNotEmpty &&
          results.values.every((r) => r.isEmpty) &&
          loading.isEmpty &&
          errors.isEmpty)
        const MkEmptyState(
          title: 'No results',
          message: 'Try another search',
          icon: MkIcons.search,
        ),
      for (final key in groups.keys)
        if (identity == widget.w.identity &&
            widget.w.allowed('/$key') &&
            ((results[key]?.isNotEmpty ?? false) || errors.contains(key))) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: MkLabel(
                groups[key]!,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
          for (final r in results[key] ?? <Map>[])
            ListTile(
              dense: true,
              title: Text(
                (r['name'] ??
                        r['receipt_no'] ??
                        r['reference'] ??
                        r['reference_no'] ??
                        '#${r['id']}')
                    .toString(),
              ),
              subtitle: Text(
                [
                  if (r['customer_name'] != null) r['customer_name'],
                  if (r['supplier_name'] != null) r['supplier_name'],
                  r['phone'] ??
                      r['barcode'] ??
                      r['created_at'] ??
                      '#${r['id']}',
                ].join(' · '),
              ),
              onTap: () => Navigator.pop(context, '/$key/${r['id']}'),
            ),
          if (errors.contains(key) || more.contains(key))
            TextButton(
              onPressed: loading.contains(key) ? null : () => load(key),
              child: MkLabel(errors.contains(key) ? 'Try again' : 'See more'),
            ),
        ],
    ],
  );
}

class _DrawerBrand extends StatelessWidget {
  const _DrawerBrand({
    required this.businessName,
    required this.closeLabel,
    required this.onClose,
  });
  final String businessName, closeLabel;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff086953), Color(0xff07483f), Color(0xff092f31)],
          stops: [0, .59, 1],
        ),
      ),
      child: CustomPaint(
        painter: const _BrandContours(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, math.max(14, top + 8), 8, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x21001715),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: const Center(
                  child: CustomPaint(
                    size: Size.square(27),
                    painter: _DrawerMark(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        const TextSpan(
                          text: mkBrandName,
                          children: [
                            TextSpan(
                              text: ' Plus',
                              style: TextStyle(
                                color: Color(0xffa0f3d4),
                                fontWeight: FontWeight.w600,
                                letterSpacing: -.4,
                              ),
                            ),
                          ],
                        ),
                        semanticsLabel: mkAppName,
                        maxLines: 1,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          fontSize: 19,
                          height: 1.2,
                          letterSpacing: .1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      businessName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xffd7eee8),
                        fontSize: 13,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClose != null) ...[
                const SizedBox(width: 4),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0x15ffffff),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(dimension: 32),
                    ),
                    MkDismissButton(
                      label: closeLabel,
                      onPressed: onClose!,
                      color: Colors.white,
                      iconSize: 19,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerMark extends CustomPainter {
  const _DrawerMark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / MkposMark.size);
    MkposMark.paint(canvas);
  }

  @override
  bool shouldRepaint(_DrawerMark oldDelegate) => false;
}

/// Contour lines stay behind the right edge, clear of the wordmark.
class _BrandContours extends CustomPainter {
  const _BrandContours();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..shader = const LinearGradient(
        colors: [Color(0x00abffe2), Color(0x28abffe2)],
      ).createShader(Rect.fromLTWH(size.width - 125, 0, 125, size.height));
    for (var i = 0; i < 6; i++) {
      final x = size.width - 114 + i * 12;
      canvas.drawPath(
        Path()
          ..moveTo(x, size.height + 1)
          ..cubicTo(
            x + 66,
            size.height * .80,
            x + 21,
            size.height * .27,
            x + 116,
            -1,
          ),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_BrandContours oldDelegate) => false;
}
