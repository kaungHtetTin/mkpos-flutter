import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/network/paged_controller.dart';
import '../../core/ui/mk_ui.dart';
import '../sell/sell_overlays.dart';
import '../sell/sell_widgets.dart';
import '../sell/sale_models.dart';
import 'inventory_controller.dart';
import 'inventory_models.dart';

Future<Object?> inventoryAction(
  BuildContext context,
  Future<Object?> Function(String? pin) run,
) async {
  String? pin;
  for (var attempt = 0; attempt < 4; attempt++) {
    try {
      return await run(pin);
    } on ApiException catch (e) {
      if (e.payload?['code'] != 'admin_pin_required' || attempt == 3) rethrow;
      if (!context.mounted) return null;
      pin = await showSellAdminPin(context, e.message);
      if (pin == null) return null;
    }
  }
  return null;
}

class InventoryProfile extends StatelessWidget {
  final InventoryController controller;
  final Map<String, dynamic> product;
  final String variant;
  final Uint8List? photo;
  final bool removePhoto;
  final bool detail;
  const InventoryProfile({
    super.key,
    required this.controller,
    required this.product,
    this.variant = 'stock',
    this.photo,
    this.removePhoto = false,
    this.detail = false,
  });
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      HeroMode(
        enabled: detail && !MediaQuery.disableAnimationsOf(context),
        child: Hero(
          tag: ('inventory-photo', product['id']),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(MkRadius.control),
            child: photo != null
                ? Image.memory(photo!, width: 88, height: 94, fit: BoxFit.cover)
                : SellPhoto(
                    controller: controller.sell,
                    product: removePhoto
                        ? {...product, 'photo_url': null}
                        : product,
                    width: 88,
                    height: 94,
                  ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: MkStack(
          gap: MkSpace.labelGap,
          children: [
            Text(
              (product['name'] ?? '').toString().isEmpty
                  ? context.tr('New product')
                  : product['name'].toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (variant.startsWith('new'))
              MkLabel(
                'Category: ${(product['category'] ?? '').toString().isEmpty ? context.tr('Uncategorized') : product['category']}',
              ),
            Text(
              (product['sku'] ?? '').toString().isEmpty
                  ? context.tr('No SKU')
                  : product['sku'].toString(),
            ),
            if (variant.startsWith('new')) ...[
              if (variant == 'new-price')
                MkLabel(
                  'Barcode: ${(product['barcode'] ?? '').toString().isEmpty ? context.tr('Not set') : product['barcode']}',
                ),
              MkLabel('Stock unit: ${product['base_unit'] ?? 'Unit'}'),
              if (variant == 'new' &&
                  (product['purchase_unit'] ?? '').toString().isNotEmpty)
                MkLabel('Purchase unit: ${product['purchase_unit']}'),
            ] else
              MkLabel(
                '${quantityLabel(saleNumber(product['stock']))} ${product['base_unit'] ?? 'Unit'} - ${inventoryStockStatus(product)}',
              ),
            if (variant == 'stock')
              Text(
                saleMoney(saleNumber(product['price']), controller.currency),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            if (variant == 'stock')
              MkLabel('per ${product['base_unit'] ?? 'Unit'}'),
          ],
        ),
      ),
    ],
  );
}

class InventoryListFooter extends StatelessWidget {
  final PagedController list;
  final MkEmptyState? empty;
  const InventoryListFooter({super.key, required this.list, this.empty});
  @override
  Widget build(BuildContext context) {
    if (list.refreshing) return const SizedBox.shrink();
    if (list.items.isEmpty) {
      if (list.loading) return const MkLoadingState();
      if (list.error != null) {
        return MkEmptyState.failure(
          message: list.error!,
          onRetry: list.exhausted ? list.refreshLoaded : list.loadMore,
        );
      }
      if (list.exhausted) {
        return empty ??
            const MkEmptyState(
              title: 'No records yet',
              message: 'New records will appear here.',
            );
      }
    }
    return MkListFooter(
      status: list.loading
          ? MkListStatus.loading
          : list.error != null
          ? MkListStatus.failed
          : list.hasMore
          ? MkListStatus.more
          : MkListStatus.exhausted,
      error: list.error,
      onLoadMore: list.exhausted ? list.refreshLoaded : list.loadMore,
      endLabel:
          "You are all caught up - ${list.items.length} ${list.items.length == 1 ? 'record' : 'records'}",
    );
  }
}
