import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';
import '../sell/sale_models.dart';
import 'catalog_model.dart' show shopFlag;
import 'order_controller.dart';
import 'shop_section.dart';

part 'configuration_copy.dart';
part 'configuration_checkout.dart';
part 'configuration_store.dart';
part 'configuration_media.dart';
part 'configuration_ai.dart';
part 'configuration_telegram.dart';

const _ai = '/shop-admin/sales-ai',
    _telegram = '$_ai/telegram',
    _settings = '/shop-admin/settings';
List<String> configurationRoutes(ShopSection section) => switch (section) {
  ShopSection.delivery || ShopSection.methods => ['new', ':id/edit'],
  ShopSection.salesAi => [
    'configure',
    'wallet',
    'topups',

    'topups/:id',
    'telegram',
    'telegram/groups/:id',
  ],
  _ => [],
};

String _copy(ShopOrdersController c, String key) =>
    c.w.auth.myanmar ? (_configurationCopy[key] ?? myanmarText(key)) : key;
Widget configurationTitle(ShopOrdersController c, List<String> p) =>
    ListenableBuilder(
      listenable: c.w.auth,
      builder: (_, _) {
        final title = switch (p[1]) {
          'methods' =>
            p.last == 'new' ? 'New payment method' : 'Edit payment method',
          'delivery' =>
            p.last == 'new' ? 'New delivery zone' : 'Edit delivery zone',
          _ => switch (p[2]) {
            'configure' => 'Sales AI configuration',
            'wallet' => 'Balance book',
            'telegram' =>
              p.length == 3
                  ? 'Telegram bot'
                  : p.last == 'new'
                  ? 'New group'
                  : 'Edit group',
            _ => p.length == 3 ? 'Top-up requests' : 'Top-up details',
          },
        };
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(_copy(c, title), maxLines: 1),
        );
      },
    );

class ShopConfigurationPage extends StatefulWidget {
  final ShopOrdersController orders;
  final ShopSection section;
  final String path;
  final VoidCallback? onLocationSaved;
  final Listenable? refreshTelegram;
  final ValueChanged<Map<String, dynamic>>? onTopup;
  const ShopConfigurationPage(
    this.orders,
    this.section,
    this.path, {
    super.key,
    this.onLocationSaved,
    this.refreshTelegram,
    this.onTopup,
  });
  @override
  State<ShopConfigurationPage> createState() => _ConfigurationState();
}

typedef _Row = Map<String, dynamic>;
_Row _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : {};
List<_Row> _rows(Object? v) =>
    v is List ? v.whereType<Map>().map(_map).toList() : [];

class _ConfigurationState extends State<ShopConfigurationPage> {
  ShopOrdersController get c => widget.orders;
  ApiClient get api => c.w.auth.api;
  String t(String k) => _copy(c, k);
  ShopSection get section => widget.section;
  String get path => widget.path;
  String get sub =>
      path == section.path ? '' : path.substring(section.path.length + 1);
  bool get method => section == ShopSection.methods;
  bool get checkout => method || section == ShopSection.delivery;
  bool get logo => section == ShopSection.logo;
  bool get owner => c.w.auth.session?.user['role'] == 'owner';
  late final String identity = c.w.identity;
  bool get active => mounted && c.w.identity == identity && c.w.allowed(path);
  bool can(String op) {
    if (!active) return false;
    if (owner) return true;
    final key = '${section.permission.split('.').first}.$op';
    final actions =
        c.w.config['action_permissions'] ??
        c.w.auth.session?.data['action_permissions'];
    return actions is List
        ? actions.contains(key)
        : c.w.permissions.contains(key) ||
              c.w.permissions.contains('ecommerce_settings');
  }

  String get currency => c.w.auth.session?.business['currency'] ?? 'Ks';
  bool get editing => sub.endsWith('/edit');
  String get endpoint => switch (section) {
    ShopSection.methods => '/shop-admin/payment-methods',
    ShopSection.delivery => '/shop-admin/delivery-zones',
    ShopSection.location => '/shop-admin/owner-location',
    ShopSection.salesAi =>
      sub.isEmpty || sub == 'configure' ? _ai : '$_ai/$sub',
    _ => _settings,
  };
  final fields = <String, TextEditingController>{};
  final query = TextEditingController();
  final form = <String, dynamic>{};
  _Row data = {}, errors = {}, connection = {};
  final List<_Row> rows = [];
  int visible = 20, generation = 0;
  bool ready = false,
      busy = false,
      loading = false,
      dirty = false,
      more = false,
      paging = false,
      removed = false,
      replaceHook = false,
      locationRequired = false,
      denied = false;
  String? error, notice, moreError;
  String search = '';
  Timer? debounce;
  Timer? mediaUndo;
  Uint8List? image, proof;
  String? fileName;
  final requestKey = const Uuid().v4();
  bool get history =>
      section == ShopSection.salesAi &&
      ['wallet', 'topups', 'telegram'].contains(sub);
  bool get writable => can(checkout && sub == 'new' ? 'create' : 'update');

  @override
  void initState() {
    super.initState();
    widget.refreshTelegram?.addListener(load);
    load();
  }

  @override
  void dispose() {
    widget.refreshTelegram?.removeListener(load);
    debounce?.cancel();
    mediaUndo?.cancel();
    query.dispose();
    for (final x in fields.values) {
      x.dispose();
    }
    super.dispose();
  }

  void update(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  String value(String key) => form[key]?.toString() ?? '';
  void change(String key, dynamic v) => update(() {
    dirty = true;
    form[key] = v;
    errors.remove(key);
    notice = null;
  });
  Future<_Row> request(
    String url, {
    String method = 'GET',
    Object? body,
  }) async {
    if (!active) throw const ApiException('Access unavailable.');
    final result = await api.request(url, method: method, body: body);
    if (!active) throw const ApiException('Access unavailable.');
    return _map(result);
  }

  void failure(Object e) {
    error = e.toString();
    if (e is ApiException) {
      errors = _map(e.payload?['errors']);
      locationRequired = e.payload?['code'] == 'shop_location_required';
    }
  }

  Future<void> load() async {
    if (!active || loading || busy || paging) return;
    final discard =
        dirty &&
        (['configure', 'telegram'].contains(sub) ||
            sub.startsWith('telegram/groups/'));
    if (discard &&
        (!await confirm(
              'Reload settings',
              'Discard unsaved changes and reload the latest settings?',
              'Reload',
            ) ||
            !active)) {
      return;
    }
    final g = ++generation;
    update(() {
      loading = true;
      error = null;
      locationRequired = false;
    });
    try {
      if (checkout && sub.isNotEmpty && !writable) {
        throw const ApiException(
          'You do not have permission to change this list.',
        );
      }
      final groupNew = sub == 'telegram/groups/new';
      final result = groupNew
          ? <String, dynamic>{}
          : history && sub != 'telegram'
          ? await fetchPage(0)
          : await request(endpoint);
      if (!active || g != generation) return;
      data = result;
      if (discard) {
        dirty = false;
        errors.clear();
      }
      if (checkout) {
        rows
          ..clear()
          ..addAll(_rows(data['items']));
        if (sub.isNotEmpty && !dirty) initCheckout();
      } else if (section == ShopSection.salesAi) {
        if (!dirty) initAi();
        if (history && sub != 'telegram') acceptPage(data, reset: true);
      } else if (!dirty) {
        form
          ..clear()
          ..addAll(data);
        if (section == ShopSection.storefront) initStore();
        if (logo || section == ShopSection.cover) image = currentImage();
      }
      if (!dirty) {
        for (final e in fields.entries) {
          e.value.text = value(e.key);
        }
      }
      ready = true;
    } catch (e) {
      if (active && g == generation) failure(e);
    } finally {
      if (active && g == generation) {
        update(() {
          loading = false;
        });
      }
    }
    if (active && sub == 'telegram' && ready && error == null) {
      await nextPage(reset: true);
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (!active || busy || loading) return;
    FocusScope.of(context).unfocus();
    update(() {
      busy = true;
      error = notice = null;
      errors = {};
    });
    try {
      await task();
    } catch (e) {
      if (active) failure(e);
    } finally {
      update(() {
        busy = false;
      });
    }
  }

  void back([Object? result]) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go(sub.isEmpty ? '/shop' : section.path);
    }
  }

  Future<void> open(String destination) async {
    if (busy || !active) return;
    void updateTopup(_Row row) {
      if (!active || sub != 'topups') return;
      update(() {
        final i = rows.indexWhere((x) => x['id'] == row['id']);
        if (i < 0) {
          rows.insert(0, row);
        } else {
          rows[i] = row;
        }
      });
    }

    final result = await context.push<Object?>(
      destination,
      extra: sub == 'topups' ? updateTopup : null,
    );
    if (!active || result is! Map) return;
    final row = _map(result);
    update(() {
      if (checkout) {
        final i = rows.indexWhere((x) => x['id'] == row['id']);
        if (i < 0) {
          rows.add(row);
        } else {
          rows[i] = row;
        }
      } else if (row['settings'] != null) {
        data = row;
      }
    });
    if (sub == 'telegram') {
      final i = rows.indexWhere((x) => x['id'] == row['id']);
      if (i >= 0) {
        update(() {
          rows[i] = row;
        });
      } else {
        await nextPage(reset: true);
      }
    }
  }

  Future<bool> confirm(String title, String description, String action) async {
    return await showMkSheet<bool>(
          context,
          title: t(title),
          child: MkStack(
            children: [
              Text(t(description)),
              MkButton(
                label: t(action),
                variant: MkButtonVariant.danger,
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).pop(true),
              ),
              button(
                'Cancel',
                () => Navigator.of(context, rootNavigator: true).pop(false),
              ),
            ],
          ),
        ) ==
        true;
  }

  Widget hint(String text) => Text(
    t(text),
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
  Widget heading(String text) =>
      Text(t(text), style: Theme.of(context).textTheme.titleSmall);
  Widget panel(String title, List<Widget> children, {IconData? icon}) =>
      MkPanel(
        child: MkStack(
          children: [
            if (title.isNotEmpty)
              Row(
                children: [
                  if (icon != null) ...[
                    MkIcon(
                      icon,
                      size: 19,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: heading(title)),
                ],
              ),
            ...children,
          ],
        ),
      );
  Widget button(
    String label,
    VoidCallback? action, {
    IconData? icon,
    bool primary = false,
  }) => MkButton(
    label: t(label),
    icon: icon,
    variant: primary ? MkButtonVariant.primary : MkButtonVariant.secondary,
    onPressed: busy ? null : action,
  );
  Widget field(
    String key,
    String label, {
    int max = 255,
    int lines = 1,
    bool required = false,
    bool numeric = false,
    bool locked = false,
    bool secret = false,
    String? placeholder,
    IconData? icon,
  }) {
    final err = errors[key];
    // EditableText saves a numeric scroll offset. Keep it separate from
    // the page scroll offset and the enclosing ExpansionTile's boolean.
    return KeyedSubtree(
      key: PageStorageKey('field-$key'),
      child: MkTextField(
        key: ValueKey('config-$key'),
        label: t(label),
        required: required,
        stackedLabel:
            MediaQuery.textScalerOf(context).scale(13) > 16 &&
            t(label).length > 12,
        controller: fields.putIfAbsent(
          key,
          () => TextEditingController(text: value(key)),
        ),
        hint: placeholder,
        readOnly: locked || !writable,
        enabled: !busy,
        obscureText: secret,
        autocorrect: !secret,
        prefix: icon == null ? null : MkIcon(icon, size: 18),
        maxLines: lines,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(signed: true)
            : null,
        inputFormatters: [LengthLimitingTextInputFormatter(max)],
        error: err is List ? err.firstOrNull?.toString() : err?.toString(),
        onChanged: (v) => change(key, v),
      ),
    );
  }

  Widget toggle(String key, String title, [String? description]) =>
      SwitchListTile.adaptive(
        key: ValueKey('config-$key'),
        contentPadding: EdgeInsets.zero,
        title: heading(title),
        subtitle: description == null ? null : hint(description),
        value: shopFlag(form[key]),
        onChanged: busy || !writable ? null : (v) => change(key, v),
      );
  Widget select(String key, String title, Map<String, String> options) =>
      MkSelect<String>(
        label: t(title),
        value: options.containsKey(value(key)) ? value(key) : null,
        options: key == 'status'
            ? {for (final e in options.entries) e.key: t(e.value)}
            : options,
        onChanged: busy || !writable ? null : (v) => change(key, v),
      );
  Widget actions(String label, VoidCallback? save, {bool cancel = true}) =>
      MkFormActions(
        secondary: cancel
            ? MkButton(
                label: t('Cancel'),
                variant: MkButtonVariant.cancel,
                onPressed: busy ? null : () => back(),
              )
            : null,
        primary: MkButton(
          label: t(label),
          busy: busy,
          onPressed: loading ? null : save,
        ),
      );
  Widget? footer() {
    if (!ready || !writable) return null;
    if (checkout) {
      return sub.isEmpty
          ? null
          : actions(
              editing
                  ? 'Save changes'
                  : method
                  ? 'Save method'
                  : 'Save delivery',
              saveCheckout,
            );
    }
    return switch (section) {
      ShopSection.storefront || ShopSection.fulfillment => actions(
        'Save changes',
        saveStore,
        cancel: section == ShopSection.storefront,
      ),
      ShopSection.logo ||
      ShopSection.cover => actions('Save changes', dirty ? saveImage : null),
      ShopSection.salesAi => aiFooter(),
      _ => null,
    };
  }

  List<Widget> content() => switch (section) {
    ShopSection.methods ||
    ShopSection.delivery => sub.isEmpty ? checkoutList() : checkoutEditor(),
    ShopSection.storefront => storefront(),
    ShopSection.fulfillment => fulfillment(),
    ShopSection.logo || ShopSection.cover => branding(),
    ShopSection.location => location(),
    ShopSection.salesAi => salesAi(),
    _ => [],
  };
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c.w, c.w.auth]),
    builder: (_, _) {
      if (!active) return const SizedBox.shrink();
      final bottom = footer();
      final add =
          ready &&
          checkout &&
          sub.isEmpty &&
          can('create') &&
          rows.length < limit;
      return MkSectionPane(
        icons: {
          for (final s in ShopSection.values)
            if (s.group == ShopGroup.configuration)
              s.path: MkIcons.named[s.icon]!,
        },
        sections: {
          if (sub.isEmpty)
            for (final s in ShopSection.values)
              if (s.group == ShopGroup.configuration && c.w.shopAccess(s))
                s.path: s.title(c.w.auth.myanmar),
        },
        selected: path,
        choose: (next) async {
          final source = context;
          final check = c.w.formExits[path];
          if (check != null && !await check()) return;
          if (!source.mounted) return;
          if (active && ModalRoute.isCurrentOf(source) == true) {
            source.pushReplacement(next);
          }
        },
        child: Stack(
          children: [
            Column(
              children: [
                if (ready && error != null)
                  Padding(
                    padding: MkSpace.pagePadding,
                    child: MkNotice(
                      message: error!,
                      tone: MkTone.danger,
                      onDismiss: () => update(() {
                        error = null;
                      }),
                    ),
                  ),
                if (ready && loading) const MkLoadingState(),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.depth == 0 &&
                          n.metrics.extentAfter < 280 &&
                          ready) {
                        if (history &&
                            more &&
                            !paging &&
                            moreError == null &&
                            !loading) {
                          nextPage();
                        }
                        if (checkout && visible < rows.length) {
                          update(() {
                            visible += 20;
                          });
                        }
                      }
                      return false;
                    },
                    child: ready && sub == 'telegram'
                        ? telegramGroups()
                        : MkPageBody(
                            scrollKey: PageStorageKey(path),
                            maxWidth: switch (section) {
                              ShopSection.storefront ||
                              ShopSection.fulfillment => AppLayout.maxContent,
                              ShopSection.logo ||
                              ShopSection.cover => AppLayout.maxForm,
                              _ => AppLayout.splitView,
                            },
                            refreshApp: c.w.refresh,
                            onRefresh: load,
                            child: MkStack(
                              gap: MkSpace.sectionGap,
                              children: [
                                if (!ready && loading)
                                  const MkLoadingState()
                                else if (!ready) ...[
                                  MkEmptyState.failure(
                                    title: t('Unable to load results'),
                                    message: error ?? t('Access unavailable.'),
                                    retryLabel: t('Retry'),
                                    onRetry: load,
                                  ),
                                  if (locationRequired && owner)
                                    button('Set your shop location', () async {
                                      await context.push(
                                        '/shop/location',
                                        extra: () {
                                          if (active) load();
                                        },
                                      );
                                    }),
                                ] else ...[
                                  if (notice != null)
                                    MkNotice(
                                      message: notice!,
                                      tone: MkTone.success,
                                    ),
                                  if ((checkout && sub.isNotEmpty) ||
                                      section == ShopSection.fulfillment ||
                                      section == ShopSection.storefront)
                                    MkSectionGrid(
                                      minWidth: 320,
                                      children: content(),
                                    )
                                  else
                                    ...content(),
                                  if (add) const SizedBox(height: 76),
                                ],
                              ],
                            ),
                          ),
                  ),
                ),
                ?bottom,
              ],
            ),
            if (add)
              Positioned(
                right: 16,
                bottom: 16,
                child: MkToolbarItem(
                  action: true,
                  child: MkAddButton(
                    tooltip: t(addLabel),
                    onPressed: () => open('$path/new'),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
