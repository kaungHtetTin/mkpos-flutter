part of 'orders.dart';

class _ProductPicker extends StatefulWidget {
  final ChatThread thread;
  const _ProductPicker(this.thread);
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final search = TextEditingController();
  Timer? timer;
  OrderData? selected;
  ShopOrdersController get c => widget.thread.owner.orders;
  String t(String v) => _t(c, v);
  late final PagedController list = PagedController(
    fetch: (query) async {
      if (!widget.thread.writable) {
        throw const ApiException('Conversation unavailable.');
      }
      final offset = int.parse(query['offset']!);
      final params = {
        'q': query['q'] ?? '',
        'after_id': offset == 0 ? '0' : '${list.items.last['id']}',
      };
      final result = await c.read(
        '${widget.thread.path}/products?${Uri(queryParameters: params).query}',
      );
      final items = orderRows(result['items']);
      return {
        'items': items,
        if (result['next_cursor'] == null) 'total': offset + items.length,
      };
    },
  );
  @override
  void initState() {
    super.initState();
    list.reload();
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    list.dispose();
    super.dispose();
  }

  void change(String value) {
    timer?.cancel();
    setState(() => selected = null);
    timer = Timer(
      const Duration(milliseconds: 300),
      () => list.reload(parameters: {'q': value.trim()}),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([list, c.w]),
    builder: (context, _) {
      final ready =
          widget.thread.writable &&
          search.text.trim() == (list.query['q'] ?? '') &&
          !list.refreshing;
      final colors = Theme.of(context).colorScheme;
      return Column(
        children: [
          Expanded(
            child: MkSearchList.separated(
              search: MkSearchField(
                controller: search,
                label: t('Search products'),
                onChanged: change,
                onClear: () => change(''),
              ),
              localShortcut: true,
              padding: const EdgeInsets.symmetric(horizontal: MkSpace.pageEdge),
              itemCount: list.items.length + 1,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == list.items.length) {
                  return _shopListFooter(
                    context,
                    list,
                    t,
                    (list.query['q'] ?? '').isNotEmpty
                        ? MkEmptyState.filtered(
                            title: t('No products found.'),
                            icon: MkIcons.product,
                            clearLabel: t('Clear search'),
                            message: t('Try another product name.'),
                            onClear: () {
                              timer?.cancel();
                              search.clear();
                              selected = null;
                              list.reload(parameters: {});
                            },
                          )
                        : _shopEmpty(
                            t,
                            MkIcons.product,
                            'No published products',
                            'Published products will appear here.',
                          ),
                    'Retry',
                  );
                }
                final item = list.items[i],
                    checked = selected?['id'] == item['id'];
                return Semantics(
                  selected: checked,
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(MkRadius.card),
                    onTap: ready ? () => setState(() => selected = item) : null,
                    child: Ink(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(MkRadius.card),
                        color: checked
                            ? colors.primaryContainer.withValues(alpha: .8)
                            : null,
                      ),
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          _productPhoto(item),
                          const SizedBox(width: 10),
                          Expanded(child: _productText(context, item)),
                          const SizedBox(width: 6),
                          MkIcon(
                            checked ? MkIcons.radioButton : MkIcons.circle,
                            size: 20,
                            color: checked ? colors.primary : colors.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          MkFormActions(
            keepInline: true,
            secondary: MkButton(
              label: t('Cancel'),
              variant: MkButtonVariant.cancel,
              onPressed: () => Navigator.pop(context),
            ),
            primary: MkButton(
              label: t('Attach product'),
              onPressed: ready && selected != null
                  ? () => Navigator.pop(context, selected)
                  : null,
            ),
          ),
        ],
      );
    },
  );
}

Widget _productPhoto(OrderData product) {
  final url = Uri.tryParse(product['photo_url'] ?? '');
  const fallback = Center(child: MkReferenceIcon('package', size: 24));
  return SizedBox.square(
    dimension: 46,
    child: url?.scheme == 'https'
        ? ClipRRect(
            borderRadius: BorderRadius.circular(MkRadius.control),
            child: Image.network(
              url.toString(),
              fit: BoxFit.cover,
              cacheWidth: 144,
              errorBuilder: (_, _, _) => fallback,
            ),
          )
        : fallback,
  );
}

Widget _productText(BuildContext context, OrderData item) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      item['name'] ?? '',
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    ),
    _small(
      context,
      [
        orderMoney(item, item['price']),
        if ((item['unit_name'] ?? '') != '') item['unit_name'],
      ].join(' / '),
    ),
    if (item['available_quantity'] is num)
      Text(
        context.tr(
          item['available_quantity'] > 0 ? 'In stock' : 'Out of stock',
        ),
        style: MkTypography.caption.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    if (item['in_stock_when_shared'] is bool)
      Text(
        context.tr(
          item['in_stock_when_shared']
              ? 'In stock when shared'
              : 'Out of stock when shared',
        ),
        style: MkTypography.caption,
      ),
  ],
);
Widget _sharedProduct(
  BuildContext context,
  ShopOrdersController c,
  OrderData item,
) {
  final url = Uri.tryParse(item['public_url'] ?? '');
  final target = url?.scheme == 'https' && url!.host.isNotEmpty
      ? url
      : item['store_slug'] != null && item['id'] != null
      ? c.w.auth.api.config.apiUrl.resolve(
          'shop/#/store/${Uri.encodeComponent(item['store_slug'])}/products/${item['id']}',
        )
      : null;
  return Material(
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(14),
    ),
    clipBehavior: Clip.antiAlias,
    child: DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!,
      child: InkWell(
        onTap: target == null
            ? null
            : () async {
                try {
                  if (await launchUrl(
                    target,
                    mode: LaunchMode.externalApplication,
                  )) {
                    return;
                  }
                } catch (_) {}
                if (context.mounted) {
                  showMkSnackBar(
                    context,
                    _t(c, 'Could not open product.'),
                    tone: MkTone.danger,
                  );
                }
              },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _productPhoto(item),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _productText(context, item),
                    _small(context, _t(c, 'Price when shared')),
                    if (target != null)
                      Text(
                        _t(c, 'View product'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<String?> chatImageType(Uint8List bytes) async {
  if (bytes.length < 12 || bytes.length > 2 * 1024 * 1024) return null;
  bool signature(int offset, List<int> pattern) =>
      listEquals(bytes.sublist(offset, offset + pattern.length), pattern);
  final ext = signature(0, [0xff, 0xd8, 0xff])
      ? 'jpg'
      : signature(0, [137, 80, 78, 71, 13, 10, 26, 10])
      ? 'png'
      : signature(0, 'RIFF'.codeUnits) && signature(8, 'WEBP'.codeUnits)
      ? 'webp'
      : null;
  if (ext == null) return null;
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      return descriptor.width <= 4096 && descriptor.height <= 4096 ? ext : null;
    } finally {
      descriptor.dispose();
    }
  } catch (_) {
    return null;
  } finally {
    buffer.dispose();
  }
}
