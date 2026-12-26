import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/customer_form_theme.dart';
import '../../core/network/api_client.dart';
import '../sell/sale_models.dart';
import '../sell/sell_overlays.dart';
import '../sell/sell_widgets.dart';
import 'inventory_controller.dart';
import 'inventory_models.dart';
import 'inventory_widgets.dart';
import 'inventory_photo.dart';

class InventoryForm extends StatefulWidget {
  final InventoryController controller;
  final int? productId;
  final InventoryPhotoPicker? photoPicker;
  const InventoryForm({
    super.key,
    required this.controller,
    this.productId,
    this.photoPicker,
  });
  @override
  State<InventoryForm> createState() => _InventoryFormState();
}

class _InventoryFormState extends State<InventoryForm> {
  FormSession? session;
  Uint8List? _encodedPhoto;
  String? _photoText;
  Map<String, dynamic> snapshot() {
    if (!identical(photo, _encodedPhoto)) {
      _encodedPhoto = photo;
      _photoText = photo == null ? null : base64Encode(photo!);
    }
    return {
      'step': step,
      'fields': {for (final e in fields.entries) e.key: e.value.text},
      'prices': {
        for (final (n, r) in prices.indexed)
          r['name']: {'manual': r['is_manual'], 'value': priceFields[n].text},
      },
      'different': buyDifferent,
      'stockPurchase': stockPurchase,
      'costPurchase': costPurchase,
      'stock': stockBase,
      'cost': costBase,
      'market': marketplaceId,
      'marketName': marketplaceName,
      'version': marketplaceVersion,
      'photo': _photoText,
      'removePhoto': removePhoto,
    };
  }

  void restoreDraft(Map<String, dynamic> d) => setState(() {
    for (final e in fields.entries) {
      e.value.text = d['fields'][e.key] ?? e.value.text;
    }
    for (final (n, p) in prices.indexed) {
      final v = d['prices'][p['name']];
      if (v != null) {
        p['is_manual'] = v['manual'];
        priceFields[n].text = v['value'];
      }
    }
    buyDifferent = d['different'];
    stockPurchase = d['stockPurchase'];
    costPurchase = d['costPurchase'];
    stockBase = saleNumber(d['stock']);
    costBase = d['cost'];
    marketplaceId = d['market'];
    marketplaceName = d['marketName'];
    marketplaceVersion = d['version'];
    photo = d['photo'] == null ? null : base64Decode(d['photo']);
    removePhoto = d['removePhoto'];
    step = d['step'];
  });
  final fields = {
    for (final key in [
      'name',
      'category',
      'sku',
      'barcode',
      'online_description',
      'base_unit',
      'purchase_unit',
      'factor',
      'stock',
      'cost',
      'low_stock_threshold',
    ])
      key: TextEditingController(),
  };
  final scroll = ScrollController();
  List<Map<String, dynamic>> prices = [];
  final priceFields = <TextEditingController>[];
  Map<String, dynamic> original = {};
  Map<String, String> errors = {};
  int step = 1;
  bool loading = true,
      busy = false,
      buyDifferent = false,
      stockPurchase = false,
      costPurchase = false,
      removePhoto = false,
      uncertain = false;
  double stockBase = 0;
  int costBase = 0;
  int? savedId, marketplaceId;
  int marketplaceVersion = 0;
  String marketplaceName = 'No marketplace category';
  Uint8List? photo;
  String? loadError, photoError;
  InventoryController get c => widget.controller;
  bool get editing => widget.productId != null;
  double get factor => saleNumber(fields['factor']!.text);
  String get unit => fields['base_unit']!.text.trim().isEmpty
      ? 'Unit'
      : fields['base_unit']!.text.trim();
  bool get hasPurchase =>
      buyDifferent &&
      fields['purchase_unit']!.text.trim().isNotEmpty &&
      factor > 1;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(load());
    });
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      await c.ensureLoaded();
      if (!c.ready) {
        throw ApiException(c.error ?? 'Unable to load product settings.');
      }
      original = editing
          ? await c.product(widget.productId!, reload: true)
          : {};
      if (!mounted) return;
      for (final key in fields.keys) {
        fields[key]!.text =
            (original[key == 'factor' ? 'purchase_conversion_factor' : key] ??
                    '')
                .toString();
      }
      fields['base_unit']!.text = (original['base_unit'] ?? 'Unit').toString();
      fields['factor']!.text = (original['purchase_conversion_factor'] ?? 1)
          .toString();
      stockBase = saleNumber(original['stock']);
      costBase = saleNumber(original['cost']).round();
      fields['stock']!.text = quantityLabel(stockBase);
      fields['cost']!.text = '$costBase';
      fields['low_stock_threshold']!.text =
          (original['low_stock_threshold'] ?? 0).toString();
      buyDifferent = fields['purchase_unit']!.text.isNotEmpty;
      marketplaceId = (original['marketplace_category_id'] as num?)?.toInt();
      marketplaceVersion =
          (original['marketplace_category_version'] as num?)?.toInt() ?? 0;
      if (original['marketplace_category'] is Map) {
        marketplaceName =
            (original['marketplace_category']['path'] ?? marketplaceId)
                .toString();
      }
      final existing = original['prices'] is List
          ? original['prices'] as List
          : [];
      final names = <String>{
        ...c.priceTypes,
        ...existing.whereType<Map>().map((p) => p['name'].toString()),
      };
      for (final name in names) {
        final matches = existing.whereType<Map>().where(
          (r) => r['name'].toString().toLowerCase() == name.toLowerCase(),
        );
        final row = matches.isEmpty ? null : matches.first;
        final rule = c.rules[name.toLowerCase()] as Map? ?? {};
        prices.add({
          'name': name,
          'is_manual': row != null
              ? row['is_manual'] != false && row['is_manual'] != 0
              : rule['pricing_mode'] != 'automatic',
        });
        priceFields.add(
          TextEditingController(
            text:
                '${row?['price'] ?? (name == 'Retail' ? original['price'] : 0) ?? 0}',
          ),
        );
      }
      setState(() => loadError = null);
    } catch (e) {
      if (mounted) setState(() => loadError = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/products');
    }
  }

  void changed(String key) {
    if (key == 'stock') {
      stockBase =
          (saleNumber(fields[key]!.text) *
                  (stockPurchase && hasPurchase ? factor : 1) *
                  1000)
              .round() /
          1000;
    }
    if (key == 'cost') {
      costBase =
          (saleNumber(fields[key]!.text) /
                  (costPurchase && hasPurchase ? factor : 1))
              .round();
    }
    if (key == 'factor' || key == 'purchase_unit') {
      if (stockPurchase) {
        stockBase =
            (saleNumber(fields['stock']!.text) *
                    (hasPurchase ? factor : 1) *
                    1000)
                .round() /
            1000;
      }
      if (costPurchase) {
        costBase =
            (saleNumber(fields['cost']!.text) / (hasPurchase ? factor : 1))
                .round();
      }
    }
    setState(() => errors.remove(key));
  }

  Widget field(
    String key,
    String label, {
    bool numeric = false,
    bool readOnly = false,
    int lines = 1,
    String? hint,
    String? help,
    Widget? suffix,
  }) => MkTextField(
    key: ValueKey('product-field-$key'),
    label: label,
    controller: fields[key],
    textInputAction: lines == 1 ? TextInputAction.next : null,
    stackedLabel: true,
    hint: hint,
    help: help,
    error: errors[key == 'factor' ? 'purchase_conversion_factor' : key],
    enabled: !busy,
    readOnly: readOnly,
    maxLines: lines,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    suffix: suffix,
    onChanged: (_) => changed(key),
  );
  Widget panel(List<Widget> children) =>
      MkPanel(child: MkStack(children: children));
  Map<String, dynamic> get profile => {
    ...original,
    'name': fields['name']!.text,
    'sku': fields['sku']!.text,
    'category': fields['category']!.text,
    'barcode': fields['barcode']!.text,
    'purchase_unit': hasPurchase ? fields['purchase_unit']!.text : null,
    'base_unit': unit,
    'stock': stockBase,
    'price': prices.isEmpty ? 0 : saleNumber(priceFields.first.text),
  };
  Future<void> choosePhotoSource() async {
    final source = await showMkSheet<ImageSource>(
      context,
      title: 'Product photo',
      layout: MkSheetLayout.menu,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MkSheetAction<ImageSource>(
            icon: MkIcons.images,
            label: 'Upload',
            value: ImageSource.gallery,
          ),
          const MkSheetAction<ImageSource>(
            icon: MkIcons.camera,
            label: 'Camera',
            value: ImageSource.camera,
          ),
        ],
      ),
    );
    if (source != null && mounted) await choosePhoto(source);
  }

  Future<void> choosePhoto(ImageSource source) async {
    try {
      final result = await (widget.photoPicker ?? pickInventoryPhoto)(
        context,
        source,
      );
      if (result != null && mounted) {
        setState(() {
          photo = result;
          removePhoto = false;
          photoError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => photoError = e.toString());
    }
  }

  Future<void> chooseMarketplace() async {
    try {
      final rows = await c.marketplaceCategories();
      if (!mounted) return;
      final selected = await showMkSheet<Map<String, dynamic>>(
        context,
        title: 'Marketplace category',
        layout: MkSheetLayout.menu,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MkSheetAction<Map<String, dynamic>>(
              icon: MkIcons.prohibit,
              label: 'No marketplace category',
              value: {},
              selected: marketplaceId == null,
            ),
            for (final row in rows)
              MkSheetAction<Map<String, dynamic>>(
                icon: MkIcons.squaresFour,
                value: row,
                selected: marketplaceId == row['id'],
                label:
                    (c.workspace.auth.myanmar
                            ? row['path_my'] ?? row['path']
                            : row['path'])
                        ?.toString() ??
                    row['name_en'].toString(),
              ),
          ],
        ),
      );
      if (selected != null && mounted) {
        setState(() {
          marketplaceId = (selected['id'] as num?)?.toInt();
          marketplaceName = (selected['path'] ?? 'No marketplace category')
              .toString();
        });
      }
    } catch (e) {
      if (mounted) showMkSnackBar(context, e.toString(), tone: MkTone.danger);
    }
  }

  Map<String, String> validate() {
    final result = <String, String>{};
    for (final key in ['name', 'sku', 'barcode', 'category']) {
      if (fields[key]!.text.length > 255) {
        result[key] = 'Use no more than 255 characters.';
      }
    }
    if (fields['name']!.text.trim().isEmpty) {
      result['name'] = 'Product name is required.';
    }
    if (unit.length > 50) {
      result['base_unit'] = 'Use no more than 50 characters.';
    }
    if (buyDifferent && fields['purchase_unit']!.text.trim().isEmpty) {
      result['purchase_unit'] = 'Enter a purchase unit.';
    }
    if (buyDifferent &&
        (factor <= 1 ||
            !factor.isFinite ||
            factor > 1000000 ||
            fields['purchase_unit']!.text.trim().toLowerCase() ==
                unit.toLowerCase())) {
      result['purchase_conversion_factor'] =
          'Purchase unit must differ and contain more than one stock unit.';
    }
    for (final key in ['stock', 'cost', 'low_stock_threshold']) {
      final n = double.tryParse(fields[key]!.text);
      if (n == null || !n.isFinite || n < 0) {
        result[key] = 'Enter a finite zero or positive number.';
      }
    }
    for (var i = 0; i < prices.length; i++) {
      if (prices[i]['is_manual'] == true) {
        final n = double.tryParse(priceFields[i].text);
        if (n == null || !n.isFinite || n < 0 || n != n.roundToDouble()) {
          result['prices.$i.price'] = 'Enter a zero or positive whole amount.';
        }
      }
    }
    if (fields['online_description']!.text.length > 4000) {
      result['online_description'] = 'Use no more than 4000 characters.';
    }
    return result;
  }

  Future<void> save() async {
    if (busy ||
        uncertain ||
        !c.can(editing ? 'products.update' : 'products.create')) {
      return;
    }
    final validation = validate();
    if (validation.isNotEmpty) {
      setState(() => errors = validation);
      showErrorsStep();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      errors = {};
    });
    final identity = c.workspace.identity;
    try {
      final priceRows = [
        for (var i = 0; i < prices.length; i++)
          {
            'name': prices[i]['name'],
            'price': prices[i]['is_manual'] == true
                ? saleNumber(priceFields[i].text).round()
                : automaticInventoryPrice(
                    costBase,
                    c.rules[prices[i]['name'].toString().toLowerCase()]
                            as Map? ??
                        {},
                  ),
            'is_manual': prices[i]['is_manual'],
          },
      ];
      final retail = priceRows.firstWhere(
        (r) => r['name'].toString().toLowerCase() == 'retail',
        orElse: () => priceRows.first,
      );
      final payload = <String, dynamic>{
        for (final key in ['name', 'sku', 'barcode', 'category'])
          key: fields[key]!.text.trim(),
        'base_unit': unit,
        'purchase_unit': buyDifferent
            ? fields['purchase_unit']!.text.trim()
            : null,
        'purchase_conversion_factor': buyDifferent ? factor : 1,
        'stock': stockBase,
        'cost': costBase,
        'low_stock_threshold': saleNumber(fields['low_stock_threshold']!.text),
        'price': retail['price'],
        'prices': priceRows,
        'is_active': true,
        if (editing)
          'online_description': fields['online_description']!.text.trim(),
        if (marketplaceId != original['marketplace_category_id']) ...{
          'marketplace_category_id': marketplaceId,
          'marketplace_category_version': marketplaceVersion,
        },
      };
      final id = savedId ?? widget.productId;
      final result = await inventoryAction(
        context,
        (pin) => c.mutation(
          id == null ? '/products' : '/products/$id',
          id == null ? 'POST' : 'PUT',
          payload,
          pin: pin,
        ),
      );
      if (result == null || !mounted || identity != c.workspace.identity) {
        return;
      }
      if (result is! Map || result['id'] is! num) {
        throw const ApiException('Invalid saved product response.');
      }
      session?.finish();
      savedId = (result['id'] as num).toInt();
      if (photo != null) {
        final updated = await c.api.uploadProductPhoto(savedId!, photo!);
        if (identity != c.workspace.identity) return;
        if (updated is Map) {
          c.records[savedId!] = Map<String, dynamic>.from(updated);
        }
        photo = null;
      } else if (removePhoto) {
        final updated = await c.api.request(
          '/products/$savedId/photo',
          method: 'DELETE',
        );
        if (identity != c.workspace.identity) return;
        if (updated is Map) {
          c.records[savedId!] = Map<String, dynamic>.from(updated);
        }
        removePhoto = false;
      }
      final saved = c.records[savedId!];
      if (saved != null) {
        c.sell.products.replaceItems(
          c.sell.products.items
              .map((r) => r['id'] == savedId ? saved : r)
              .toList(),
        );
      }
      try {
        await c.reconcile();
      } catch (_) {
        c.notice = 'Product saved. Refresh the list to update totals.';
      }
      if (mounted && identity == c.workspace.identity) {
        showMkSnackBar(context, 'Product saved', tone: MkTone.success);
        back();
      }
    } catch (e) {
      if (!mounted || identity != c.workspace.identity) return;
      if (e is ApiException &&
          (e.status == null || e.status! >= 500) &&
          savedId == null &&
          !editing) {
        uncertain = true;
        session?.finish();
      }
      final raw = e is ApiException ? (e.payload?['errors']) : null;
      setState(
        () => errors = raw is Map
            ? raw.map(
                (k, v) => MapEntry(
                  k.toString(),
                  v is List ? v.first.toString() : v.toString(),
                ),
              )
            : {
                'general': savedId != null
                    ? 'Product saved, but the photo could not be completed. Retry safely on this product. $e'
                    : e.toString(),
              },
      );
      showErrorsStep();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void moveToStep(int next) {
    FocusScope.of(context).unfocus();
    setState(() => step = next);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void showErrorsStep() {
    if (errors.keys.any(
      (k) => [
        'name',
        'sku',
        'barcode',
        'category',
        'marketplace_category_id',
        'photo',
        'online_description',
      ].contains(k),
    )) {
      step = 1;
    } else if (errors.keys.any(
      (k) => [
        'base_unit',
        'purchase_unit',
        'purchase_conversion_factor',
        'stock',
        'cost',
        'low_stock_threshold',
      ].contains(k),
    )) {
      step = 2;
    } else if (errors.keys.any((k) => k.startsWith('prices') || k == 'price')) {
      step = 3;
    }
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
    final targets = {
      ...fields,
      'purchase_conversion_factor': fields['factor'],
      for (final (n, field) in priceFields.indexed) 'prices.$n.price': field,
    };
    focusFormError(
      context,
      errors.keys
          .map((k) => targets[k])
          .whereType<TextEditingController>()
          .firstOrNull,
    );
  }

  @override
  void dispose() {
    session?.dispose();
    for (final f in fields.values) {
      f.dispose();
    }
    for (final f in priceFields) {
      f.dispose();
    }
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!loading && loadError == null) {
      session ??= FormSession(
        context,
        c.workspace.formExits,
        snapshot,
        () => busy,
        key: editing ? null : WorkStore.key(c.workspace.workScope, 'product'),
        restore: restoreDraft,
      );
      session!.changed();
    }
    return Theme(
      data: MkCustomerFormStyle.theme(Theme.of(context)),
      child: PopScope(
        canPop: !busy,
        child: loading
            ? const Padding(
                padding: MkSpace.pagePadding,
                child: MkLoadingState(),
              )
            : loadError != null
            ? MkPageBody(
                child: MkStack(
                  children: [
                    MkNotice(message: loadError!, tone: MkTone.danger),
                    MkButton(label: 'Retry', onPressed: load),
                  ],
                ),
              )
            : Column(
                children: [
                  MkFormSteps(
                    step: step - 1,
                    labels: const ['Basic', 'Inventory', 'Prices'],
                    onStep: busy || uncertain
                        ? null
                        : (index) => moveToStep(index + 1),
                  ),
                  Expanded(
                    child: MkRefreshIndicator(
                      onRefresh: () => c.refresh(),
                      child: MkMotion(
                        value: step,
                        effect: MkEffect.step,
                        child: SingleChildScrollView(
                          controller: scroll,
                          padding: MkSpace.pagePadding,
                          child: MkStack(
                            gap: MkSpace.sectionGap,
                            children: [
                              if (errors['general'] != null)
                                MkNotice(
                                  message: errors['general']!,
                                  tone: MkTone.danger,
                                ),
                              if (uncertain)
                                const MkNotice(
                                  message: 'Save status is unconfirmed. Check Products before creating again.',
                                  tone: MkTone.warning,
                                ),
                              if (step == 1) ...[
                                panel([
                                  Row(
                                    children: [
                                      if (photo != null)
                                        Image.memory(
                                          photo!,
                                          width: 100,
                                          height: 100,
                                          fit: BoxFit.cover,
                                        )
                                      else if (!removePhoto)
                                        SellPhoto(
                                          controller: c.sell,
                                          product: original,
                                          width: 100,
                                          height: 100,
                                        )
                                      else
                                        const SizedBox(
                                          width: 100,
                                          height: 100,
                                          child: MkIcon(
                                            MkIcons.image,
                                            size: 36,
                                          ),
                                        ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: MkStack(
                                          gap: MkSpace.labelGap,
                                          children: [
                                            const MkLabel('Product photo'),
                                            const MkLabel(
                                              'Square 1 x 1 - maximum 50 KB',
                                            ),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              children: [
                                                TextButton(
                                                  onPressed: busy
                                                      ? null
                                                      : choosePhotoSource,
                                                  child: MkLabel(
                                                    photo != null ||
                                                            original['photo_url'] !=
                                                                    null &&
                                                                !removePhoto
                                                        ? 'Change photo'
                                                        : 'Add photo',
                                                  ),
                                                ),
                                                if (photo != null ||
                                                    original['photo_url'] !=
                                                            null &&
                                                        !removePhoto)
                                                  TextButton(
                                                    onPressed: busy
                                                        ? null
                                                        : () {
                                                            final old = photo,
                                                                removed =
                                                                    removePhoto;
                                                            setState(() {
                                                              photo = null;
                                                              removePhoto =
                                                                  true;
                                                            });
                                                            offerUndo(context, 'Photo removed', () {
                                                              if (mounted &&
                                                                  !busy &&
                                                                  photo ==
                                                                      null) {
                                                                setState(() {
                                                                  photo = old;
                                                                  removePhoto =
                                                                      removed;
                                                                });
                                                              }
                                                            });
                                                          },
                                                    child: const MkLabel(
                                                      'Remove',
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (photoError != null)
                                    MkNotice(
                                      message: photoError!,
                                      tone: MkTone.danger,
                                    ),
                                  if (errors['photo'] != null)
                                    MkLabel(errors['photo']!),
                                ]),
                                MkPanel(
                                  child: MkResponsiveColumns.inPanel(
                                    primary: MkStack(
                                      children: [
                                        field(
                                          'name',
                                          'Product name *',
                                          hint: 'e.g. Premium Jasmine Rice',
                                        ),
                                        field(
                                          'category',
                                          'Category',
                                          hint: 'Choose or type category',
                                          suffix: IconButton(
                                            tooltip: context.tr(
                                              'Choose category',
                                            ),
                                            onPressed: busy
                                                ? null
                                                : () async {
                                                    final value = await showMkSheet<String>(
                                                      context,
                                                      title: 'Category',
                                                      layout:
                                                          MkSheetLayout.menu,
                                                      child: Column(
                                                        children: [
                                                          for (final name
                                                              in c.categories)
                                                            MkSheetAction<
                                                              String
                                                            >(
                                                              icon: Icons
                                                                  .category_outlined,
                                                              label: name,
                                                              literal: true,
                                                              value: name,
                                                              selected:
                                                                  fields['category']!
                                                                      .text ==
                                                                  name,
                                                            ),
                                                        ],
                                                      ),
                                                    );
                                                    if (value != null &&
                                                        mounted) {
                                                      setState(
                                                        () =>
                                                            fields['category']!
                                                                    .text =
                                                                value,
                                                      );
                                                    }
                                                  },
                                            icon: const MkIcon(MkIcons.expand),
                                          ),
                                        ),
                                        MkStack(
                                          gap: MkSpace.xs,
                                          children: [
                                            MkLabel(
                                              'Marketplace category (optional)',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium,
                                            ),
                                            MkFieldWidth(
                                              child: TextFormField(
                                                key: ValueKey(
                                                  'marketplace-$marketplaceId-$marketplaceName',
                                                ),
                                                initialValue: marketplaceName,
                                                readOnly: true,
                                                enabled: !busy,
                                                maxLines: null,
                                                onTap: chooseMarketplace,
                                                decoration: InputDecoration(
                                                  errorText:
                                                      errors['marketplace_category_id'],
                                                  suffixIcon: IconButton(
                                                    tooltip: context.tr(
                                                      'Choose marketplace category',
                                                    ),
                                                    onPressed: busy
                                                        ? null
                                                        : chooseMarketplace,
                                                    icon: const MkIcon(
                                                      MkIcons.expand,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    secondary: MkStack(
                                      children: [
                                        field('sku', 'SKU', hint: 'Optional'),
                                        field(
                                          'barcode',
                                          'Barcode',
                                          hint: 'Scan or type',
                                          suffix: IconButton(
                                            tooltip: context.tr(
                                              'Scan barcode for product',
                                            ),
                                            onPressed: busy
                                                ? null
                                                : () async {
                                                    final value =
                                                        await showSellBarcodeScanner(
                                                          context,
                                                        );
                                                    if (value != null &&
                                                        mounted) {
                                                      setState(
                                                        () =>
                                                            fields['barcode']!
                                                                    .text =
                                                                value,
                                                      );
                                                    }
                                                  },
                                            icon: const MkIcon(MkIcons.barcode),
                                          ),
                                        ),
                                        if (editing)
                                          field(
                                            'online_description',
                                            'Description (optional)',
                                            lines: 3,
                                            hint: 'Describe this product',
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              if (step == 2) ...[
                                InventoryProfile(
                                  controller: c,
                                  product: profile,
                                  variant: widget.productId == null
                                      ? 'new'
                                      : 'inventory',
                                  photo: photo,
                                  removePhoto: removePhoto,
                                ),
                                MkResponsiveColumns.form(
                                  primary: panel([
                                    field(
                                      'base_unit',
                                      'Stock unit',
                                      readOnly: editing,
                                      help: editing
                                          ? 'Stock unit is fixed to preserve stock, costs and history.'
                                          : 'The unit used to count inventory and set selling prices.',
                                    ),
                                    CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const MkLabel(
                                        'Buy in a different unit?',
                                      ),
                                      value: buyDifferent,
                                      onChanged: busy
                                          ? null
                                          : (v) => setState(() {
                                              buyDifferent = v ?? false;
                                              if (!buyDifferent) {
                                                fields['purchase_unit']!
                                                    .clear();
                                                fields['factor']!.text = '1';
                                                stockPurchase = costPurchase =
                                                    false;
                                                fields['stock']!.text =
                                                    quantityLabel(stockBase);
                                                fields['cost']!.text =
                                                    '$costBase';
                                              }
                                            }),
                                    ),
                                    if (buyDifferent) ...[
                                      field(
                                        'purchase_unit',
                                        'Purchase unit',
                                        hint: 'e.g. Carton',
                                      ),
                                      field(
                                        'factor',
                                        'How many $unit in 1 ${fields['purchase_unit']!.text.isEmpty ? 'purchase unit' : fields['purchase_unit']!.text}?',
                                        numeric: true,
                                      ),
                                      if (hasPurchase)
                                        Text(
                                          '1 ${fields['purchase_unit']!.text} = ${quantityLabel(factor)} $unit',
                                        ),
                                    ],
                                  ]),
                                  secondary: MkStack(
                                    gap: MkSpace.sectionGap,
                                    children: [
                                      panel([
                                        if (hasPurchase)
                                          MkSelect<String>(
                                            label: 'Stock entry unit',
                                            value: stockPurchase
                                                ? 'purchase'
                                                : 'base',
                                            options: {
                                              'base': unit,
                                              'purchase':
                                                  fields['purchase_unit']!.text,
                                            },
                                            onChanged: busy
                                                ? null
                                                : (v) => setState(() {
                                                    stockPurchase =
                                                        v == 'purchase';
                                                    fields['stock']!.text =
                                                        quantityLabel(
                                                          stockBase /
                                                              (stockPurchase
                                                                  ? factor
                                                                  : 1),
                                                        );
                                                  }),
                                          ),
                                        field(
                                          'stock',
                                          '${editing ? 'Current' : 'Opening'} stock (${stockPurchase && hasPurchase ? fields['purchase_unit']!.text : unit})',
                                          numeric: true,
                                          help:
                                              'Stock: ${quantityLabel(stockBase)} $unit',
                                        ),
                                        if (hasPurchase)
                                          MkSelect<String>(
                                            label: 'Cost entry unit',
                                            value: costPurchase
                                                ? 'purchase'
                                                : 'base',
                                            options: {
                                              'base': unit,
                                              'purchase':
                                                  fields['purchase_unit']!.text,
                                            },
                                            onChanged: busy
                                                ? null
                                                : (v) => setState(() {
                                                    costPurchase =
                                                        v == 'purchase';
                                                    fields['cost']!.text =
                                                        quantityLabel(
                                                          costBase *
                                                              (costPurchase
                                                                  ? factor
                                                                  : 1),
                                                        );
                                                  }),
                                          ),
                                        field(
                                          'cost',
                                          'Purchase cost per ${costPurchase && hasPurchase ? fields['purchase_unit']!.text : unit} (${c.currency})',
                                          numeric: true,
                                          help:
                                              'Stored cost: ${saleMoney(costBase, c.currency)} per $unit',
                                        ),
                                      ]),
                                      panel([
                                        field(
                                          'low_stock_threshold',
                                          'Low-stock threshold ($unit)',
                                          numeric: true,
                                        ),
                                      ]),
                                    ],
                                  ),
                                ),
                              ],
                              if (step == 3) ...[
                                InventoryProfile(
                                  controller: c,
                                  product: profile,
                                  variant: widget.productId == null
                                      ? 'new-price'
                                      : 'inventory',
                                  photo: photo,
                                  removePhoto: removePhoto,
                                ),
                                MkLabel('Selling prices are per $unit.'),
                                MkAdaptiveGrid(
                                  minItemWidth: 390,
                                  children: [
                                    for (var i = 0; i < prices.length; i++)
                                      panel([
                                        MkLabel(
                                          '${prices[i]['name']} Price',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        MkSelect<String>(
                                          label:
                                              '${prices[i]['name']} pricing mode',
                                          translateOptions: true,
                                          value: prices[i]['is_manual'] == true
                                              ? 'manual'
                                              : 'automatic',
                                          options: {
                                            'manual': 'Manual',
                                            if ((c.rules[prices[i]['name']
                                                        .toString()
                                                        .toLowerCase()]
                                                    as Map?)?['pricing_mode'] ==
                                                'automatic')
                                              'automatic': 'Automatic',
                                          },
                                          onChanged: busy
                                              ? null
                                              : (v) => setState(
                                                  () => prices[i]['is_manual'] =
                                                      v != 'automatic',
                                                ),
                                        ),
                                        if (prices[i]['is_manual'] ==
                                            false) ...[
                                          const MkLabel(
                                            'Automatically calculated from cost with markup and rounding.',
                                          ),
                                          MkLabel(
                                            'Markup: ${c.rules[prices[i]['name'].toString().toLowerCase()]?['markup_percent'] ?? 0}% - Rounding: ${c.rules[prices[i]['name'].toString().toLowerCase()]?['rounding'] ?? 1}',
                                          ),
                                          Text(
                                            saleMoney(
                                              automaticInventoryPrice(
                                                costBase,
                                                c.rules[prices[i]['name']
                                                            .toString()
                                                            .toLowerCase()]
                                                        as Map? ??
                                                    {},
                                              ),
                                              c.currency,
                                            ),
                                          ),
                                        ] else
                                          MkTextField(
                                            key: ValueKey('product-price-$i'),
                                            label:
                                                '${prices[i]['name']} price (${c.currency}/$unit)',
                                            stackedLabel: true,
                                            controller: priceFields[i],
                                            enabled: !busy,
                                            keyboardType: TextInputType.number,
                                            error: errors['prices.$i.price'],
                                          ),
                                      ]),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  MkFormActions(
                    secondary: MkButton(
                      label: step == 1
                          ? (editing ? 'Previous' : 'Cancel')
                          : 'Previous',
                      variant: MkButtonVariant.cancel,
                      onPressed: busy
                          ? null
                          : () async {
                              if (step == 1) {
                                if (session != null &&
                                        !await session!.leave() ||
                                    !mounted) {
                                  return;
                                }
                                back();
                              } else {
                                moveToStep(step - 1);
                              }
                            },
                    ),
                    primary: MkButton(
                      label: step < 3 ? 'Continue' : 'Save product',
                      busy: busy,
                      onPressed:
                          busy ||
                              uncertain ||
                              (step == 3 &&
                                  !c.can(
                                    editing
                                        ? 'products.update'
                                        : 'products.create',
                                  ))
                          ? null
                          : () {
                              if (step < 3) {
                                moveToStep(step + 1);
                              } else {
                                unawaited(save());
                              }
                            },
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
