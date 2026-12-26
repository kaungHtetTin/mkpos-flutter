import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';
import '../workspace/workspace_controller.dart';

typedef SetupData = Map<String, dynamic>;
const shopStages = [1, 4, 5, 6, 7];
const businessStages = ['Business basics', 'Payments', 'Add a product'];
const shopTitles = [
  'Shop details',
  'Payments',
  'Products',
  'Sales AI',
  'Review',
];

bool _blank(Object? value) => value == null || value.toString().trim().isEmpty;
bool hasPayment(List methods) => methods.whereType<Map>().any(
  (m) =>
      m['is_active'] != false &&
      m['is_active'] != 0 &&
      m['is_active'] != '0' &&
      (m['type'] == 'cash' ||
          m['type'] == 'transfer' && !_blank(m['account_no'])),
);

/// Missing essentials override a stale completion flag. Optional images, shop
/// visibility, AI and choosing to close the shop never trigger onboarding.
int? businessStep(Map data) {
  final basics = data['basics'], progress = data['progress'];
  if (basics is Map &&
      ['name', 'currency', 'timezone'].any((k) => _blank(basics[k]))) {
    return 1;
  }
  final methods = data['payment_methods'];
  if (methods is List && !methods.contains('Cash')) {
    return progress == null || progress['step'] == 1 ? 1 : 2;
  }
  if (progress?['status'] == 'pending') {
    return ((progress['step'] as int?) ?? 1).clamp(1, 3);
  }
  return null;
}

int? shopStep(Map location, Map? settings) {
  if (location['submitted'] == false) return 0;
  if (location['submitted'] != true) return null;
  final progress = location['setup'];
  int? step;
  if (progress?['status'] == 'pending') {
    final n = progress['step'] ?? 1;
    final index = shopStages.indexWhere((id) => id >= n);
    step = index < 0 ? 5 : index + 1;
  }
  if (settings != null) {
    if ([
      'display_name',
      'slug',
      'price_type',
    ].any((k) => _blank(settings[k]))) {
      return 1;
    }
    if (!hasPayment(settings['payment_methods'] as List? ?? []) &&
        (step == null || step > 2)) {
      return 2;
    }
  }
  return step;
}

class SetupCheck {
  final int? step;
  final SetupData data;
  final SetupData? location;
  const SetupCheck(this.step, this.data, {this.location});
  static Future<SetupCheck> read(WorkspaceController w, bool shop) async {
    final identity = w.identity;
    Future<SetupData> fetch(String path) async {
      final result = await w.auth.api.request(path);
      if (w.identity != identity || result is! SetupData) {
        throw const ApiException('Unable to load setup.');
      }
      return result;
    }

    if (!shop) {
      final data = await fetch('/business-setup');
      return SetupCheck(businessStep(data), data);
    }
    final location = await fetch('/shop-admin/owner-location');
    if (location['submitted'] != true) {
      return SetupCheck(shopStep(location, null), {}, location: location);
    }
    final data = await fetch('/shop-admin/settings');
    return SetupCheck(shopStep(location, data), data, location: location);
  }
}

/// Mounted once per workspace identity. Deferral only closes the wizard for
/// this session. It never clears a missing requirement or marks a step saved.
class SetupPrompt extends StatefulWidget {
  final WorkspaceController workspace;
  final String path;
  final bool drawerOpen;
  final Object config;
  const SetupPrompt(
    this.workspace,
    this.path,
    this.drawerOpen,
    this.config, {
    super.key,
  });
  @override
  State<SetupPrompt> createState() => _SetupPromptState();
}

class _SetupPromptState extends State<SetupPrompt> {
  final pending = <bool, SetupCheck>{};
  final failed = <bool>{}, checked = <bool>{}, deferred = <bool>{};
  bool running = false, open = false;
  int revision = 0;
  WorkspaceController get w => widget.workspace;
  bool get atShop => widget.path == '/shop';
  bool get atRoot => widget.path.split('/').length == 2;
  bool eligible(bool shop) => w.allowed(shop ? '/shop/setup' : '/setup');
  @override
  void initState() {
    super.initState();
    schedule();
  }

  @override
  void didUpdateWidget(covariant SetupPrompt old) {
    super.didUpdateWidget(old);
    if (!identical(widget.config, old.config) ||
        widget.path != old.path ||
        widget.drawerOpen != old.drawerOpen) {
      if (!identical(widget.config, old.config)) checked.clear();
      if (widget.path != old.path && atRoot) {
        if (atShop &&
            (!old.path.startsWith('/shop/') || pending[true]?.step == 0)) {
          checked.remove(true);
        }
      }
      schedule();
    }
  }

  void schedule() {
    final ticket = ++revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ticket == revision) check();
    });
  }

  bool get visible =>
      mounted &&
      atRoot &&
      !widget.drawerOpen &&
      !open &&
      ModalRoute.of(context)?.isCurrent == true;
  Future<void> check() async {
    if (!visible || running || !eligible(false)) return;
    running = true;
    try {
      for (final shop in [false, true]) {
        if (!visible || shop && !atShop || !eligible(shop)) continue;
        if (!checked.contains(shop)) {
          try {
            final result = await SetupCheck.read(w, shop);
            if (!mounted || !eligible(shop)) return;
            failed.remove(shop);
            if (result.step != null) {
              pending[shop] = result;
            } else {
              pending.remove(shop);
            }
          } catch (_) {
            if (!mounted) return;
            failed.add(shop);
          }
          checked.add(shop);
          setState(() {});
        }
        if (visible &&
            (!shop || atShop) &&
            pending.containsKey(shop) &&
            !failed.contains(shop) &&
            !deferred.contains(shop)) {
          await launch(shop);
          return;
        }
      }
    } finally {
      running = false;
    }
  }

  Future<void> launch(bool shop) async {
    if (!visible || !eligible(shop)) return;
    deferred.add(shop);
    setState(() => open = true);
    final result = await context.push<bool>(
      shop ? '/shop/setup' : '/setup',
      extra: running && !failed.contains(shop) ? pending[shop] : null,
    );
    if (!mounted) return;
    setState(() {
      open = false;
      checked.remove(shop);
      if (result == true) pending.remove(shop);
    });
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) {
      running = false;
      check();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!atRoot || open || !eligible(false)) return const SizedBox.shrink();
    final shop =
        atShop &&
        eligible(true) &&
        (pending.containsKey(true) || failed.contains(true));
    if (!pending.containsKey(shop) && !failed.contains(shop)) {
      return const SizedBox.shrink();
    }
    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        dense: true,
        leading: const MkIcon(MkIcons.listChecks),
        title: MkLabel(shop ? 'Shop setup' : 'Finish business setup'),
        subtitle: MkLabel(
          failed.contains(shop)
              ? 'Unable to load setup.'
              : pending[shop]!.step == 0
              ? 'Set your shop location'
              : 'Resume setup',
        ),
        trailing: const MkIcon(MkIcons.chevronRight),
        onTap: () => launch(shop),
      ),
    );
  }
}
