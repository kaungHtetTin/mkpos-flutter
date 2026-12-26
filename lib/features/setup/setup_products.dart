part of 'setup_page.dart';

extension _SetupProducts on _SetupState {
  void reloadProducts() {
    debounce?.cancel();
    if (productScroll.hasClients) productScroll.jumpTo(0);
    products.reload(parameters: {'q': search.text.trim()});
  }

  Future<void> publish(bool published, [SetupData? item]) => run(() async {
    final target = item == null
        ? 'bulk?${Uri(queryParameters: products.query).query}'
        : '${item['id']}';
    await w.auth.api.request(
      '/shop-admin/publications/$target',
      method: 'PUT',
      body: {
        'published': published,
        if (item != null) 'unit': item['unit'] ?? 'base',
      },
    );
    if (active) await products.refreshLoaded();
  });
  List<Widget> publicationList() {
    final rows = products.items;
    final disabled =
        locked ||
        products.loading ||
        rows.isEmpty ||
        products.query['q'] != search.text.trim();
    return [
      SizedBox(
        height: 320,
        child: NotificationListener<ScrollNotification>(
          onNotification: (event) {
            if (event.metrics.extentAfter < 160 &&
                products.error == null &&
                !locked) {
              products.loadMore();
            }
            return false;
          },
          child: MkSearchList.builder(
            controller: productScroll,
            localShortcut: true,
            search: AbsorbPointer(
              absorbing: locked,
              child: MkSearchField(
                controller: search,
                label: 'Search products',
                onChanged: (_) {
                  debounce?.cancel();
                  update(
                    () => debounce = Timer(
                      const Duration(milliseconds: 320),
                      reloadProducts,
                    ),
                  );
                },
              ),
            ),
            afterSearch: MkStack(
              children: [
                Row(
                  children: [
                    for (final enable in [true, false])
                      Expanded(
                        child: TextButton(
                          onPressed: disabled ? null : () => publish(enable),
                          child: MkLabel(
                            enable ? 'Publish all' : 'Unpublish all',
                          ),
                        ),
                      ),
                  ],
                ),
                const MkLabel(
                  'Applies to all products matching your search, across every page.',
                ),
              ],
            ),
            primary: false,
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == rows.length) {
                if (rows.isEmpty && products.loading) {
                  return const MkLoadingState();
                }
                if (rows.isEmpty && products.error == null) {
                  return const MkEmptyState(
                    title: 'No matching products.',
                    message: 'Search name, SKU, barcode or category',
                  );
                }
                return products.loading
                    ? const MkLoadingMore()
                    : const SizedBox.shrink();
              }
              final row = rows[i];
              final price =
                  row[row['unit'] == 'purchase'
                      ? 'purchase_price'
                      : 'base_price'];
              return CheckboxListTile(
                dense: true,
                title: Text(row['name'] ?? ''),
                subtitle: Text("${price ?? '–'} ${row['currency'] ?? ''}"),
                value: shopFlag(row['published']),
                onChanged: disabled ? null : (v) => publish(v == true, row),
              );
            },
          ),
        ),
      ),
      if (products.error != null)
        MkEmptyState.failure(
          message: products.error!,
          onRetry: products.loadMore,
        ),
    ];
  }
}
