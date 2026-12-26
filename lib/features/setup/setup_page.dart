import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/ui/mk_ui.dart';
import '../settings/settings.dart' show BusinessZonePicker;
import '../shop/catalog_model.dart' show shopFlag;
import '../shop/order_controller.dart';
import '../shop/shop_configuration.dart';
import '../shop/shop_section.dart';
import '../workspace/workspace_controller.dart';
import 'setup_check.dart';

part 'business_steps.dart';
part 'shop_steps.dart';
part 'setup_products.dart';

class SetupPage extends StatefulWidget {
  final WorkspaceController workspace;
  final ShopOrdersController orders;
  final bool shop;
  final SetupCheck? initial;
  final ValueChanged<SetupData> onChanged;
  const SetupPage({
    super.key,
    required this.workspace,
    required this.orders,
    required this.shop,
    required this.initial,
    required this.onChanged,
  });
  @override
  State<SetupPage> createState() => _SetupState();
}

class _SetupState extends State<SetupPage> {
  WorkspaceController get w => widget.workspace;
  bool get shop => widget.shop;
  late final String identity = w.identity;
  bool get active =>
      mounted &&
      identity == w.identity &&
      w.allowed(shop ? '/shop/setup' : '/setup');
  final fields = <String, TextEditingController>{};
  final methods = <String>{};
  final accounts = <SetupData>[];
  void update(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  void redraw() => update(() {});
  final search = TextEditingController();
  Timer? debounce;
  late final products = PagedController(
    fetch: (params) => w.auth.api.request(
      '/shop-admin/publications?${Uri(queryParameters: params).query}',
    ),
  )..addListener(redraw);
  final scroll = ScrollController();
  final productScroll = ScrollController();
  final updates = <String>{};
  SetupData data = {}, ai = {}, flags = {};
  bool busy = false, loading = false, childBusy = false, tracked = false;
  int step = 1;
  String? error;
  Map errors = {};
  List<String> get titles => shop ? shopTitles : businessStages;
  bool get done => step > titles.length;
  bool get locked => busy || loading || childBusy;
  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      init(widget.initial!);
    } else {
      load();
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    debounce?.cancel();
    search.dispose();
    products.dispose();
    scroll.dispose();
    productScroll.dispose();
    super.dispose();
  }

  String value(String key) => fields[key]?.text.trim() ?? '';
  void put(String k, Object? v) =>
      fields.putIfAbsent(k, TextEditingController.new).text =
          v?.toString() ?? '';
  void init(SetupCheck model) {
    step = model.step ?? titles.length + 1;
    data = model.data;
    if (shop) {
      tracked = model.location?['setup']?['status'] == 'pending';
      initShop();
    } else {
      initBusiness();
    }
  }

  Future<void> load() async {
    if (locked || !active) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final model = await SetupCheck.read(w, shop);
      if (!active) return;
      init(model);
    } catch (e) {
      if (active) error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<SetupData> request(
    String path, {
    String method = 'GET',
    SetupData? body,
  }) async {
    if (!active) throw const ApiException('Your account changed.');
    final result = await w.auth.api.request(path, method: method, body: body);
    if (!active) throw const ApiException('Your account changed.');
    if (result is! SetupData) throw const ApiException('Unable to load setup.');
    return result;
  }

  void move(int next) {
    debounce?.cancel();
    FocusScope.of(context).unfocus();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      error = null;
      errors = {};
      step = next;
    });
    if (shop) prepareStep();
  }

  void close() {
    if (locked) return;
    final changed = widget.onChanged;
    final owner = w, scope = identity;
    if (context.canPop()) {
      context.pop(done);
    } else {
      context.go(shop ? '/shop' : w.defaultPath);
    }
    if (updates.isNotEmpty) {
      WidgetsBinding.instance.endOfFrame.then((_) {
        if (owner.identity == scope) changed({'modules': updates.toList()});
      });
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (locked || !active) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
      errors = {};
    });
    try {
      await task();
    } catch (e) {
      if (!active) return;
      error = e.toString();
      if (e is ApiException && e.payload?['errors'] is Map) {
        errors = e.payload!['errors'];
      }
      if (scroll.hasClients) scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() => run(() async {
    if (shop) {
      await saveShop();
    } else {
      await saveBusiness();
    }
    if (active) move(step + 1);
  });
  Future<void> image(bool cover, {bool remove = false}) => run(() async {
    final key = cover ? 'cover_data_url' : 'receipt_logo_data_url';
    if (remove) {
      await request('/settings/logo', method: 'DELETE');
      data[key] = null;
    } else {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (file == null || !active) return;
      final limit = cover ? 2097152 : 524288;
      if ((await file.length() ?? 0) > limit) {
        throw const ApiException('Invalid logo or file too large.');
      }
      final bytes = await file.readAsBytes();
      if (!active) return;
      if (bytes.isEmpty || bytes.length > limit) {
        throw const ApiException('Invalid logo or file too large.');
      }
      final result = cover
          ? await w.auth.api.uploadShopCover(file.name, bytes)
          : await w.auth.api.uploadShopLogo(file.name, bytes);
      if (!active) return;
      if (result is Map && result[key] != null) {
        data[key] = result[key];
      } else {
        data[key] = (await request(
          shop ? '/shop-admin/settings' : '/business-setup',
        ))[key];
      }
    }
    updates.add('settings');
  });
  Widget branding(bool cover) {
    final raw = data[cover ? 'cover_data_url' : 'receipt_logo_data_url'];
    final uri = raw is String && raw.startsWith('data:image/')
        ? Uri.tryParse(raw)?.data
        : null;
    return Expanded(
      child: Column(
        children: [
          if (uri != null)
            Image.memory(
              uri.contentAsBytes(),
              height: 58,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const MkIcon(MkIcons.imageBroken),
            )
          else
            MkIcon(
              cover ? MkIcons.panorama : MkIcons.shop,
              size: 34,
              color: Theme.of(context).colorScheme.primary,
            ),
          TextButton(
            onPressed: locked ? null : () => image(cover),
            child: MkLabel(cover ? 'Shop cover' : 'Business logo'),
          ),
          if (!shop && uri != null)
            TextButton(
              onPressed: locked ? null : () => image(false, remove: true),
              child: const MkLabel('Remove logo'),
            ),
        ],
      ),
    );
  }

  Widget field(
    String key,
    String label, {
    bool required = false,
    bool readOnly = false,
    bool numeric = false,
    int max = 255,
    int lines = 1,
    String? apiKey,
  }) {
    final issue = errors[apiKey ?? key];
    return MkTextField(
      key: ValueKey('setup-$key'),
      controller: fields.putIfAbsent(key, TextEditingController.new),
      label: label,
      required: required,
      enabled: !locked,
      readOnly: readOnly,
      maxLines: lines,
      error: issue is List ? issue.firstOrNull?.toString() : issue?.toString(),
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : null,
      inputFormatters: [LengthLimitingTextInputFormatter(max)],
    );
  }

  Widget panel(List<Widget> children) =>
      MkPanel(child: MkStack(children: children));
  Widget progress() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, label) in titles.indexed)
        Expanded(
          child: InkWell(
            onTap: locked || i + 1 >= step ? null : () => move(i + 1),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Column(
                children: [
                  Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < step
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  MkLabel(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: i + 1 == step
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
  Widget finish() => panel([
    MkIcon(
      MkIcons.checkCircle,
      size: 48,
      color: Theme.of(context).colorScheme.primary,
    ),
    MkLabel(
      shop ? 'Your shop setup is saved' : 'Your business is ready',
      style: Theme.of(context).textTheme.titleLarge,
      textAlign: TextAlign.center,
    ),
    Text(value(shop ? 'display_name' : 'name'), textAlign: TextAlign.center),
    if (!shop)
      Text(
        [value('currency'), ...methods].join(' · '),
        textAlign: TextAlign.center,
      ),
  ]);
  @override
  Widget build(BuildContext context) {
    final location = shop && step == 0;
    final failed = !loading && error != null && data.isEmpty;
    final previous = step > 1 && !done;
    final aiMissing = shop && step >= 4 && !done && ai.isEmpty;
    return PopScope(
      canPop: !locked && !previous && updates.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !locked) {
          if (previous) {
            move(step - 1);
          } else {
            close();
          }
        }
      },
      child: MkPageScaffold(
        title: shop ? 'Shop setup' : 'Business setup',
        actions: [
          TextButton(
            onPressed: locked ? null : w.auth.toggleLanguage,
            child: Text(w.auth.myanmar ? 'EN' : 'မြန်မာ'),
          ),
          if (!done)
            IconButton(
              tooltip: context.tr('Finish later'),
              onPressed: locked ? null : close,
              icon: const MkIcon(MkIcons.close),
            ),
        ],
        body: loading
            ? const Align(
                alignment: Alignment.topCenter,
                child: MkLoadingState(),
              )
            : failed
            ? MkEmptyState.failure(message: error!, onRetry: load)
            : location
            ? ShopConfigurationPage(
                widget.orders,
                ShopSection.location,
                '/shop/location',
                onLocationSaved: load,
              )
            : Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 608),
                        child: MkRefreshIndicator(
                          onRefresh: refreshDraft,
                          child: SingleChildScrollView(
                            controller: scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: MkSpace.pagePadding,
                            child: MkStack(
                              children: [
                                if (!done) ...[
                                  progress(),
                                  MkLabel(
                                    titles[step - 1],
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                  MkLabel(
                                    (shop
                                        ? shopDescriptions
                                        : businessDescriptions)[step - 1],
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                                if (error != null)
                                  MkNotice(
                                    message: error!,
                                    tone: MkTone.danger,
                                  ),
                                if (done)
                                  finish()
                                else if (shop)
                                  ...shopBody()
                                else
                                  ...businessBody(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  MkFormActions(
                    secondary: done
                        ? null
                        : MkButton(
                            label: previous ? 'Back' : 'Finish later',
                            variant: MkButtonVariant.secondary,
                            onPressed: locked
                                ? null
                                : previous
                                ? () => move(step - 1)
                                : close,
                          ),
                    primary: MkButton(
                      label: done
                          ? 'Back to workspace'
                          : aiMissing
                          ? 'Retry'
                          : shop && step == 3
                          ? 'Continue'
                          : shop && step == 5
                          ? 'Save shop setup'
                          : !shop && step == 3
                          ? 'Finish setup'
                          : 'Save & continue',
                      busy: busy,
                      onPressed: locked
                          ? null
                          : done
                          ? close
                          : aiMissing
                          ? loadAi
                          : save,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> refreshDraft() async {
    if (locked || done) return;
    await run(() async {
      final check = await SetupCheck.read(w, shop);
      if (!active) return;
      if (check.step == null) {
        move(titles.length + 1);
        return;
      }
      if (shop && check.step == 0) {
        move(0);
        return;
      }
      data = check.data;
      if (shop && step == 3) await products.refreshLoaded();
    });
  }
}
