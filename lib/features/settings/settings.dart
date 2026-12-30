import '../legal_link.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';
import '../inventory/inventory_widgets.dart';
import '../auth/account_deletion.dart';
import 'backup_download.dart';
import '../printing/receipt_printer.dart';
import '../printing/barcode_layout.dart';
import '../workspace/workspace_controller.dart';
import '../workspace/assistant_shortcut.dart';
import '../workspace/navigation_copy.dart';
import '../workspace/workspace_modules.dart';
part 'appearance.dart';

part 'business.dart';
part 'output.dart';
part 'printer.dart';
part 'prices.dart';
part 'data.dart';

typedef _Row = Map<String, dynamic>;
const settingsSections = {
  'account': ('Account', 'Profile and sign-in password', MkIcons.customer),
  'shop': ('Business', 'Business identity', MkIcons.shop),
  'timezone': (
    'Time zone',
    'Business dates and operating hours',
    MkIcons.globe,
  ),
  'receipt': ('Receipt', 'Content and layout', MkIcons.sales),
  'barcode': ('Barcode', 'Label paper and content', MkIcons.barcode),
  'printer': ('Printer', 'Device connection and paper', MkIcons.printer),
  'payments': (
    'Payment methods',
    'Accepted payment methods',
    MkIcons.creditCard,
  ),
  'prices': ('Price types', 'Selling price rules', MkIcons.tag),
  'security': ('Security', 'Protected actions', MkIcons.shieldCheck),
  'data': ('Data tools', 'Backup and restore', MkIcons.database),
  'appearance': (
    'Personalization',
    'Theme, landing page and shortcuts',
    MkIcons.slidersHorizontal,
  ),
  'language': ('Language', 'Display language', MkIcons.translate),
  'about': ('About', 'Application information', MkIcons.info),
};
const _groups = {
  'Identity & Business': ['account', 'shop', 'timezone'],
  'Output & Device': ['receipt', 'barcode', 'printer', 'appearance'],
  'Administration': ['payments', 'prices', 'security', 'data', 'language'],
  'Help': ['about'],
};
const _staff = {
  'account',
  'receipt',
  'barcode',
  'printer',
  'appearance',
  'about',
};
String settingsTitle(List<String> parts) => switch (parts.last) {
  'new' => 'New price type',
  'edit' => 'Edit price type',
  'reset' => 'Start with a fresh business',
  'restore' => 'Restore backup',
  _ => settingsSections[parts.last]?.$1 ?? 'Settings',
};

class SettingsPage extends StatelessWidget {
  const SettingsPage(
    this.w,
    this.parts,
    this.onSaved, {
    super.key,
    this.barcodePrinter = false,
  });
  final bool barcodePrinter;
  final WorkspaceController w;
  final List<String> parts;
  final ValueChanged<Map<String, dynamic>> onSaved;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: w,
    builder: (context, _) {
      final owner = w.auth.session?.user['role'] == 'owner';
      if (!w.allowed('/settings')) return const SizedBox.shrink();
      if (parts.length > 1 && !owner && !_staff.contains(parts[1])) {
        return const MkPageBody(
          child: MkNotice(message: 'Owner access required.'),
        );
      }
      final body = parts.last == 'appearance'
          ? _Appearance(w)
          : _Section(
              this,
              owner,
              key: ValueKey((w.identity, owner, parts.join('/'))),
            );
      if (parts.length != 2 || w.auth.offline) return body;
      return MkSectionPane(
        icons: {for (final e in settingsSections.entries) e.key: e.value.$3},
        sections: {
          for (final e in settingsSections.entries)
            if ((owner || _staff.contains(e.key)) &&
                w.allowed('/settings/${e.key}'))
              e.key: e.value.$1,
        },
        selected: parts.last,
        choose: (id) async {
          final check = w.formExits['/settings/${parts.last}'];
          if (check != null && !await check()) return;
          if (context.mounted && ModalRoute.isCurrentOf(context) == true) {
            context.pushReplacement('/settings/$id');
          }
        },
        child: body,
      );
    },
  );
}

class _Section extends StatefulWidget {
  const _Section(this.page, this.owner, {super.key});
  final SettingsPage page;
  final bool owner;
  @override
  State<_Section> createState() => _SettingsState();
}

class _SettingsState extends State<_Section> {
  WorkspaceController get w => widget.page.w;
  ApiClient get api => w.auth.api;
  List<String> get parts => widget.page.parts;
  String get section => parts.last;
  bool get priceEdit => section == 'new' || section == 'edit';
  bool get trial =>
      w.auth.session?.data['subscription']?['access_type'] == 'trial';
  bool get restricted =>
      trial || w.auth.session?.data['subscription']?['is_valid'] == false;
  late final String scope;
  bool get current =>
      mounted &&
      w.identity == scope &&
      w.allowed('/settings') &&
      (widget.owner == (w.auth.session?.user['role'] == 'owner'));
  bool loading = true, busy = false, dirty = false;
  int requestId = 0;
  String? error, notice;
  final scroll = ScrollController();
  final inputs = <String, TextEditingController>{};
  final methods = <TextEditingController>[];
  final errors = <String, String>{};
  _Row original = {}, draft = {};
  Uint8List? preview;
  String? previewError;
  String previewPaper = '';
  late bool barcodePrinter = widget.page.barcodePrinter;
  final paired = <String, String>{};
  int? pairedTotal;
  bool listing = false;
  String? listError;
  int listId = 0;
  Timer? debounce;
  int previewId = 0;
  Uint8List? backup;
  String? backupName;
  TextEditingController input(String id) => inputs.putIfAbsent(
    id,
    () => TextEditingController(text: draft[id]?.toString() ?? ''),
  );
  String value(String id) => inputs[id]?.text ?? draft[id]?.toString() ?? '';
  @override
  void initState() {
    super.initState();
    scope = w.identity;
    if (!const {
      'settings',
      'about',
      'data',
      'prices',
      'reset',
      'restore',
    }.contains(section)) {
      w.formExits[_path] = _leave;
    }
    if (section == 'printer') {
      scroll.addListener(() {
        if (value('connection') == 'bluetooth' &&
            !busy &&
            !listing &&
            listError == null &&
            paired.length < (pairedTotal ?? 0) &&
            scroll.position.extentAfter < 260) {
          unawaited(listPaired());
        }
      });
    }
    load();
  }

  @override
  void dispose() {
    if (w.formExits[_path] == _leave) w.formExits.remove(_path);
    debounce?.cancel();
    scroll.dispose();
    for (final c in [...inputs.values, ...methods]) {
      c.dispose();
    }
    super.dispose();
  }

  void changeMethod(TextEditingController? c) {
    setState(() {
      dirty = true;
      if (c == null) {
        methods.add(TextEditingController());
      } else {
        methods.remove(c);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          c.dispose();
        });
      }
    });
  }

  void redraw(VoidCallback change) {
    if (mounted) setState(change);
  }

  void update(String key, dynamic v) {
    setState(() {
      draft[key] = v;
      errors.remove(key);
      dirty = true;
    });
    if (section == 'receipt') queuePreview();
  }

  Future<_Row> read(String path) async {
    final result = await api.request(path);
    if (result is! _Row) throw const ApiException('Invalid server response.');
    return result;
  }

  Future<void> load() async {
    final id = ++requestId;
    final path = switch (section) {
      'settings' || 'account' => null,
      'about' => '/contact-settings',
      'timezone' => '/settings/timezone',
      'prices' || 'edit' || 'new' => '/price-types',
      'data' => '/data/status',
      _ => '/settings',
    };
    try {
      final data = section == 'printer'
          ? await loadPrinter()
          : path == null
          ? <String, dynamic>{}
          : await read(path);
      if (!current ||
          id != requestId ||
          dirty ||
          busy && section != 'timezone') {
        return;
      }
      if (inputs.isNotEmpty || methods.isNotEmpty) {
        final old = [...inputs.values, ...methods];
        inputs.clear();
        methods.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final c in old) {
            c.dispose();
          }
        });
      }
      original = data;
      draft = {...data};
      if (section == 'account') {
        final user = w.auth.session!.user;
        draft = {'name': user['name'], 'email': user['email']};
      }
      if (priceEdit) initPrice();
      if (section == 'payments') {
        final names = value('payment_methods')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toSet();
        if (names.isEmpty) names.add('Cash');
        for (final name in names) {
          methods.add(TextEditingController(text: name));
        }
      }
      if (section == 'receipt') queuePreview();
      if (section == 'printer' && value('connection') == 'bluetooth') {
        unawaited(listPaired(reset: true));
      }
      originalForm = _values();
      loading = false;
      error = null;
    } catch (e) {
      if (!current || id != requestId) return;
      error = message(e);
    }
    if (mounted) setState(() {});
  }

  String message(Object e) => e is ApiException
      ? e.message
      : 'Could not complete this action. Please try again.';
  Future<void> refresh() async {
    if (busy) return;
    await w.refresh();
    if (!current || dirty || busy) return;
    await load();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      notice = null;
      errors.clear();
    });
    try {
      await task();
    } catch (e) {
      if (!mounted || !current) return;
      final fields = e is ApiException ? (e.payload?['errors']) : null;
      if (fields is Map) {
        fields.forEach(
          (k, v) => errors[k.toString()] = v is List && v.isNotEmpty
              ? v.first.toString()
              : v.toString(),
        );
      }
      errors['general'] = errors.isEmpty ? message(e) : errors.values.first;
      focusFormError(
        context,
        inputs.entries
            .where((e) => errors.containsKey(e.key))
            .firstOrNull
            ?.value,
      );
      if (scroll.hasClients) scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String get _path => '/${parts.join('/')}';
  String? originalForm;
  String _values() => jsonEncode({
    ...draft,
    for (final e in inputs.entries)
      if (e.value.text != (draft[e.key] ?? '').toString()) e.key: e.value.text,
    '_methods': methods.map((m) => m.text).toList(),
  });
  bool _asking = false;
  Future<bool> _leave() async {
    if (busy || _asking) return false;
    if (originalForm == null || originalForm == _values()) return true;
    _asking = true;
    try {
      return await showMkConfirmation(
        context,
        title: 'Unsaved changes',
        message: 'Discard these changes?',
        confirmLabel: 'Discard',
      );
    } finally {
      _asking = false;
    }
  }

  void back([Object? result]) {
    if (!current || ModalRoute.of(context)?.isCurrent != true) return;
    if (w.auth.offline && section == 'printer') {
      context.go('/sell');
      return;
    }
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go(parts.length > 2 ? '/settings/${parts[1]}' : '/settings');
    }
  }

  Future<void> open(String path) async {
    final result = await context.push<Object>('/settings/$path');
    if (!mounted || !current) return;
    if (result is _Row && section == 'prices') {
      setState(() => original = result);
    }
    if (result != null) {
      setState(() => notice = result is String ? result : 'Price type saved.');
    }
  }

  Future<void> save() => run(() async {
    FocusScope.of(context).unfocus();
    if (section == 'printer') {
      await savePrinter(printerConfig());
      back('Printer settings saved on this device.');
      return;
    }
    if (priceEdit) return savePrice();
    if (section == 'reset' || section == 'restore') return replaceData();
    if (section == 'account') return saveAccount();
    if (section == 'timezone') return saveZone();
    final patch = switch (section) {
      'shop' => {
        for (final k in ['shop_name', 'shop_address', 'shop_phone', 'currency'])
          k: value(k).trim(),
      },
      'payments' => {'payment_methods': paymentValue()},
      'security' => {'admin_pin': value('admin_pin')},
      'language' => {'language': value('language')},
      'receipt' || 'barcode' => outputPatch(),
      _ => throw const ApiException('Unknown settings section.'),
    };
    if (section == 'security' && value('admin_pin').trim().isEmpty) {
      throw const ApiException('Enter a new admin PIN.');
    }
    if (section == 'shop' &&
        (value('shop_name').trim().isEmpty ||
            value('currency').trim().isEmpty)) {
      throw const ApiException('Enter the shop name and currency.');
    }
    // Laravel requires shop_name and language even on a staff layout update.
    final latest = await read('/settings');
    if (!mounted || !current) return;
    if (latest['shop_name'] == null || latest['language'] == null) {
      throw const ApiException('Incomplete settings. Refresh before saving.');
    }
    final result = await inventoryAction(context, (pin) {
      if (!current) throw const ApiException('Account changed.');
      return api.request(
        '/settings',
        method: 'PUT',
        body: {
          'shop_name': latest['shop_name'],
          'language': latest['language'],
          ...patch,
          'authorization_pin': ?pin,
        },
      );
    });
    if (!current || result == null) return;
    if (result is! _Row || result['shop_name'] == null) {
      throw const ApiException('Settings save could not be confirmed.');
    }
    final saved = Map<String, dynamic>.of(result)
      ..remove('admin_pin')
      ..remove('authorization_pin')
      ..remove('owner_password');
    widget.page.onSaved(saved);
    if (section == 'language' || section == 'shop') await w.refresh();
    if (current && section == 'language') {
      w.auth.setLanguage(saved['language'] ?? patch['language']);
    }
    back('Settings saved.');
  });
  Widget small(String text) => MkLabel(
    text,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
  Widget panel(String title, List<Widget> children, [String? subtitle]) =>
      MkPanel(
        title: title,
        subtitle: subtitle,
        child: MkStack(children: children),
      );
  Widget field(
    String id,
    String label, {
    bool secret = false,
    int lines = 1,
    TextInputType? type,
    bool enabled = true,
  }) {
    final key = ValueKey('setting-$id');
    if (secret) {
      return MkPasswordField(
        key: key,
        label: label,
        controller: input(id),
        stackedLabel: true,
        newPassword:
            id == 'password' ||
            id == 'password_confirmation' ||
            id == 'admin_pin' && section == 'security',
        error: errors[id],
        onChanged: (v) => update(id, v),
      );
    }
    return MkTextField(
      key: key,
      label: label,
      controller: input(id),
      enabled: enabled,
      stackedLabel: true,
      maxLines: lines,
      textInputAction: lines > 1
          ? null
          : const {
              'name',
              'shop_name',
              'shop_title',
              'phone',
              'address',
              'email_from',
              'printer_name',
            }.contains(id)
          ? TextInputAction.next
          : TextInputAction.done,
      keyboardType: type,
      error: errors[id],
      onChanged: (v) => update(id, v),
    );
  }

  Widget number(String id, String label, {bool enabled = true}) => field(
    id,
    label,
    type: const TextInputType.numberWithOptions(decimal: true),
    enabled: enabled,
  );
  Widget select(
    String id,
    String label,
    Map<String, String> options, {
    bool enabled = true,
  }) => MkSelect<String>(
    translateOptions: true,
    label: label,
    stackedLabel: true,
    value: options.containsKey(value(id)) ? value(id) : null,
    options: options,
    onChanged: enabled ? (v) => update(id, v) : null,
  );
  Widget toggle(String id, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: MkLabel(label, style: Theme.of(context).textTheme.bodyMedium),
    value: value(id) == '1',
    onChanged: (v) => update(id, v ? '1' : '0'),
  );
  Widget action(String label, VoidCallback? tap, {bool danger = false}) =>
      MkButton(
        label: label,
        onPressed: busy ? null : tap,
        variant: danger ? MkButtonVariant.danger : MkButtonVariant.secondary,
      );
  Widget row(IconData icon, String title, String copy, VoidCallback? tap) =>
      InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MkSpace.cardInset,
            vertical: MkSpace.sm,
          ),
          child: Row(
            children: [
              MkIconTile(icon),
              const SizedBox(width: MkIconTile.gap),
              Expanded(
                child: MkStack(
                  gap: 0,
                  children: [
                    MkLabel(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    MkLabel(
                      copy,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (tap != null)
                MkIcon(
                  MkIcons.chevronRight,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      );
  Widget group(String title, List<Widget> rows) => MkStack(
    gap: MkSpace.fieldGap,
    children: [
      MkLabel(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      MkPanel(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  indent:
                      MkSpace.cardInset + MkIconTile.extent + MkIconTile.gap,
                ),
              r,
            ],
          ],
        ),
      ),
    ],
  );
  Future<void> chooseAssistant() async {
    final pref = w.assistantShortcut;
    final mode = await showMkSheet<AssistantPlacement>(
      context,
      title: 'Wyne Wyne shortcut',
      layout: MkSheetLayout.picker,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in AssistantPlacement.values)
            MkSheetAction(
              value: mode,
              label: mode.label,
              selected: pref.placement == mode,
              icon: switch (mode) {
                AssistantPlacement.floating => MkIcons.sparkle,
                AssistantPlacement.appBar => MkIcons.arrowLineUp,
                AssistantPlacement.hidden => MkIcons.eyeSlash,
              },
            ),
        ],
      ),
    );
    if (!current || mode == null) return;
    final saved = await pref.select(mode);
    if (!saved && current) {
      setState(() => notice = 'Shortcut changed for this session only.');
    }
  }

  List<Widget> overview() => [
    for (final g in _groups.entries)
      if (widget.owner || g.value.any(_staff.contains))
        group(g.key, [
          for (final id in g.value)
            if (widget.owner || _staff.contains(id))
              Builder(
                builder: (_) {
                  final (title, copy, icon) = settingsSections[id]!;
                  return row(icon, title, copy, () => open(id));
                },
              ),
        ]),
    group('Device feedback', [
      ValueListenableBuilder<bool>(
        valueListenable: MkHaptics.enabled,
        builder: (context, enabled, _) => SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: MkSpace.cardInset,
          ),
          secondary: const MkIconTile(MkIcons.deviceMobile),
          title: const MkLabel('Haptic feedback'),
          value: enabled,
          onChanged: (value) async {
            if (!await MkHaptics.change(value) && current) {
              setState(
                () => notice = 'Feedback changed for this session only.',
              );
            }
          },
        ),
      ),
    ]),
    if (!w.auth.offline)
      group('Wyne Wyne', [
        ListenableBuilder(
          listenable: w.assistantShortcut,
          builder: (_, _) => row(
            MkIcons.sparkle,
            'Wyne Wyne shortcut',
            w.assistantShortcut.placement.label,
            chooseAssistant,
          ),
        ),
      ]),
  ];
  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return MkPageBody(
        onRefresh: refresh,
        child: MkStack(
          children: [
            MkNotice(message: error!, tone: MkTone.danger),
            action('Try again', load),
          ],
        ),
      );
    }
    if (loading) {
      return const Padding(
        padding: MkSpace.pagePadding,
        child: MkLoadingState(),
      );
    }
    final saveLabel = switch (section) {
      'account' => 'Save account',
      'shop' => 'Save shop',
      'timezone' => 'Save time zone',
      'payments' => 'Save methods',
      'security' => 'Save security',
      'language' => 'Save language',
      'receipt' => 'Save receipt',
      'barcode' => 'Save barcode',
      'printer' => 'Save printer',
      'new' || 'edit' => 'Save price type',
      'restore' => restricted ? null : 'Restore backup',
      'reset' => 'Reset business data',
      _ => null,
    };
    final children = switch (section) {
      'settings' => overview(),
      'about' => about(),
      'prices' => prices(),
      'new' || 'edit' => priceForm(),
      'data' => dataTools(),
      'restore' || 'reset' => replacementForm(),
      'receipt' || 'barcode' || 'printer' => output(),
      _ => business(),
    };
    final content = Column(
      children: [
        Expanded(
          child: MkRefreshIndicator(
            onRefresh: refresh,
            child: SingleChildScrollView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              child: MkContentFrame(
                maxWidth: switch (section) {
                  'settings' ||
                  'receipt' ||
                  'barcode' ||
                  'printer' ||
                  'account' ||
                  'security' => AppLayout.maxContent,
                  'shop' ||
                  'payments' ||
                  'prices' ||
                  'data' => AppLayout.splitView,
                  _ => AppLayout.maxForm,
                },
                child: Padding(
                  padding: MkSpace.pagePadding,
                  child: IgnorePointer(
                    ignoring: busy,
                    child: MkStack(
                      gap: MkSpace.sectionGap,
                      children: [
                        if (notice != null)
                          MkNotice(
                            message: notice!,
                            onDismiss: () => setState(() => notice = null),
                          ),
                        if (errors['general'] != null)
                          MkNotice(
                            message: errors['general']!,
                            tone: MkTone.danger,
                          ),
                        if (section == 'settings')
                          MkSectionGrid(children: children)
                        else if (const {
                          'receipt',
                          'barcode',
                          'printer',
                          'new',
                          'edit',
                          'security',
                        }.contains(section))
                          MkSectionGrid(minWidth: 360, children: children)
                        else
                          ...children,
                        if (section == 'prices') const SizedBox(height: 72),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (saveLabel != null)
          MkFormActions(
            secondary: section == 'receipt'
                ? action('Test', testPrint)
                : MkButton(
                    label: 'Cancel',
                    variant: MkButtonVariant.cancel,
                    onPressed: busy
                        ? null
                        : () async {
                            if (await _leave() && mounted) back();
                          },
                  ),
            primary: MkButton(
              label: saveLabel,
              variant: ['restore', 'reset'].contains(section)
                  ? MkButtonVariant.danger
                  : MkButtonVariant.primary,
              busy:
                  busy &&
                  !['reset', 'restore', 'shop', 'printer'].contains(section),
              onPressed: busy ? null : save,
            ),
          ),
      ],
    );
    if (section != 'prices') return content;
    return Stack(
      children: [
        content,
        Positioned(
          right: 16,
          bottom: 16,
          child: MkToolbarItem(
            action: true,
            child: MkAddButton(
              tooltip: context.tr('New price type'),
              onPressed: busy ? null : () => open('prices/new'),
            ),
          ),
        ),
      ],
    );
  }
}
