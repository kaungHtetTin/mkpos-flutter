part of 'orders.dart';

class CatalogEditor extends StatefulWidget {
  final CatalogResource model;
  final int? id;
  final String? type;
  const CatalogEditor(this.model, {super.key, this.id, this.type});
  @override
  State<CatalogEditor> createState() => _EditorState();
}

class _EditorState extends State<CatalogEditor> {
  CatalogResource get m => widget.model;
  String t(String v) => _t(m.c, v);
  late final epoch = m.epoch;
  bool get editing => widget.id != null;
  bool get allowed => epoch == m.epoch && m.can(editing ? 'update' : 'create');
  bool get flash => form['type'] == 'flash_sale';
  bool busy = false, loading = false, ready = false;
  String? error;
  final errors = <String, String>{};
  final alert = GlobalKey();
  final form = <String, dynamic>{};
  final products = <OrderData>[];
  final controls = <String, TextEditingController>{};
  String timezone = '';
  @override
  void initState() {
    super.initState();
    if (widget.type == 'flash_sale') m.discountSettings = settings;
    if (allowed) load();
  }

  @override
  void dispose() {
    if (m.discountSettings == settings) m.discountSettings = null;
    for (final v in controls.values) {
      v.dispose();
    }
    super.dispose();
  }

  void update(VoidCallback action) => setState(action);
  Future<void> load() async {
    if (loading || busy || !allowed) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      OrderData item = {};
      if (m.contacts) {
        final rows = orderRows((await m.request(publicContacts))['items']);
        if (editing) {
          final r = rows.where((r) => r['id'] == widget.id).firstOrNull;
          if (r == null) {
            throw const ApiException('This record is unavailable.');
          }
          item = r;
        } else if (rows.length >= 100) {
          throw const ApiException('A shop can have up to 100 contacts.');
        }
      } else if (m.catalog) {
        item = await m.request('$publications/${widget.id}');
      } else {
        final result = await m.request(
          editing ? '$promotions/${widget.id}' : '$promotions?limit=1',
        );
        timezone = result['timezone'] ?? m.c.timezone;
        if (editing) item = result['promotion'];
      }
      if (!mounted || !allowed) return;
      if (!ready) {
        if (m.contacts) {
          form.addAll({'platform': 'phone', 'label': '', 'value': '', ...item});
        } else if (m.catalog) {
          form.addAll({
            ...item,
            'unit': item['unit'] ?? 'base',
            'description': item['description'] ?? '',
            'published': shopFlag(item['published']),
          });
        } else {
          form.addAll({
            'name': '',
            'code': '',
            'type': widget.type,
            'minimum_subtotal': 0,
            'discount_type': 'percentage',
            'discount_value': 10,
            ...item,
            'enabled': !editing || shopFlag(item['enabled']),
            for (final k in ['starts_at', 'ends_at'])
              k: _scheduleLocal(m, item[k], timezone),
          });
          if (editing) {
            m.editTitle.value = flash ? 'Edit flash sale' : 'Edit coupon';
          }
        }
        ready = true;
      }
    } catch (e) {
      if (mounted) error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget field(
    String key,
    String label, {
    OrderData? row,
    String prefix = '',
    int? limit,
    int lines = 1,
    TextInputType? keyboard,
    Widget? suffix,
    bool live = false,
  }) {
    final target = row ?? form;
    final id = target == form ? key : "${target['product_id']}.$key";
    final input = controls.putIfAbsent(
      id,
      () => TextEditingController(text: target[key]?.toString() ?? ''),
    );
    return MkTextField(
      key: ValueKey(id),
      stackedLabel: true,
      label: t(label),
      enabled: !busy,
      controller: input,
      maxLines: lines,
      error: errors['$prefix$key'],
      keyboardType: keyboard,
      suffix: suffix,
      inputFormatters: limit == null
          ? null
          : [LengthLimitingTextInputFormatter(limit)],
      onChanged: (v) {
        if (key == 'code' && v != v.toUpperCase()) {
          v = v.toUpperCase();
          input.value = input.value.copyWith(
            text: v,
            composing: TextRange.empty,
          );
        }
        target[key] = v;
        if (live || errors.containsKey('$prefix$key')) {
          setState(() {
            errors.remove('$prefix$key');
            error = errors.values.firstOrNull;
          });
        }
      },
    );
  }

  Widget select(
    String key,
    String label,
    Map<String, String> options, {
    OrderData? row,
    String prefix = '',
  }) {
    final target = row ?? form;
    return MkSelect<String>(
      key: ValueKey('$prefix$key'),
      stackedLabel: true,
      label: t(label),
      value: target[key],
      options: options,
      error: errors['$prefix$key'],
      onChanged: busy
          ? null
          : (v) {
              if (v == null || v == target[key]) return;
              setState(() {
                target[key] = v;
                errors.remove('$prefix$key');
                if (key == 'platform') {
                  form['value'] = '';
                  controls['value']?.clear();
                  errors.remove('value');
                }
              });
            },
    );
  }

  Widget panel(List<Widget> items) => MkPanel(child: MkStack(children: items));
  List<Widget> contact() {
    final p = form['platform'];
    final number = ['viber', 'whatsapp'].contains(p);
    return [
      Text(t('These contacts are shown publicly in your customer shop.')),
      panel([
        select(
          'platform',
          'Platform',
          platforms.map((k, v) => MapEntry(k, t(v))),
        ),
      ]),
      panel([field('label', 'Label (optional)', limit: 100)]),
      panel([
        field(
          'value',
          p == 'phone'
              ? 'Phone number'
              : p == 'email'
              ? 'Email address'
              : number
              ? 'Phone number or contact link'
              : 'Contact link',
          limit: 500,
          keyboard: p == 'phone'
              ? TextInputType.phone
              : p == 'email'
              ? TextInputType.emailAddress
              : number
              ? TextInputType.text
              : TextInputType.url,
        ),
        if (number)
          _small(
            context,
            t(
              'Use an international phone number starting with +, or a full HTTP/HTTPS contact link.',
            ),
          ),
      ]),
    ];
  }

  List<Widget> publication() {
    final r = form;
    final unit = _unit(r),
        price = _price(m, r),
        published = r['published'] as bool;
    Widget product(bool preview) => Row(
      children: [
        _productImage(m, r, size: 56),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r['name'], style: _strong),
              _small(
                context,
                preview ? unit : r['category'] ?? r['base_unit'] ?? '',
              ),
              if (preview) ...[
                Text(price, style: _strong),
                _publicationBadge(m, published),
              ] else
                _stockBadge(m, r, editor: true),
            ],
          ),
        ),
      ],
    );
    return [
      panel([product(false)]),
      MkNotice(
        message: t(
          'Inventory and prices are managed in Products. Online prices follow the shop price type.',
        ),
      ),
      panel([
        Text(t('Public product information'), style: _strong),
        _small(
          context,
          t('This information will be shown to online customers.'),
        ),
        select('unit', 'Online selling unit', {
          'base': r['base_unit'] ?? '',
          if (r['purchase_unit'] != null &&
                  saleNumber(r['purchase_conversion_factor']) > 0 ||
              r['unit'] == 'purchase')
            'purchase': r['purchase_unit'] ?? t('Unavailable'),
        }),
        field(
          'description',
          'Online description',
          limit: 4000,
          lines: 4,
          live: true,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: _small(
            context,
            "${r['description'].toString().characters.length} / 4000",
          ),
        ),
        MkNotice(
          message:
              "${r['price_type'] ?? 'Retail'} ${t('price')} · $price / $unit",
          tone: MkTone.success,
        ),
        _small(
          context,
          t(
            'Prices follow the shop price type. Set a valid product price before publishing.',
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(t('Publish online')),
          subtitle: _small(
            context,
            t('Visible to online customers when published.'),
          ),
          value: published,
          onChanged: (v) => setState(() => r['published'] = v!),
        ),
        if (errors['published'] != null)
          MkNotice(message: errors['published']!, tone: MkTone.danger),
      ]),
      panel([
        Row(
          children: [
            const MkIcon(MkIcons.eye, size: 19),
            const SizedBox(width: 6),
            Expanded(child: Text(t('Online preview'), style: _strong)),
          ],
        ),
        _small(context, t('This is how your product appears to customers.')),
        product(true),
        if (r['description'] != '') Text(r['description']),
      ]),
    ];
  }

  void showError(String text) {
    error = text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && alert.currentContext != null) {
        Scrollable.ensureVisible(alert.currentContext!, alignment: .15);
      }
    });
  }

  Future<void> save() async {
    if (busy || loading || !allowed || !ready) return;
    errors.clear();
    error = null;
    OrderData payload;
    if (m.contacts) {
      payload = {
        'platform': form['platform'],
        'label': (form['label'] ?? '').toString().trim(),
        'value': form['value'].toString().trim(),
      };
      final problem = contactValidation(payload['platform'], payload['value']);
      if (problem != null) errors['value'] = t(problem);
    } else if (m.catalog) {
      payload = {
        for (final key in ['published', 'unit', 'description']) key: form[key],
      };
    } else {
      payload = promotionPayload();
    }
    if (errors.isNotEmpty) {
      setState(() => showError(errors.values.first));
      return;
    }
    setState(() => busy = true);
    try {
      final saved = await m.write(
        context,
        editing ? '${m.path}/${widget.id}' : m.path,
        method: editing ? 'PUT' : 'POST',
        action: editing ? 'update' : 'create',
        body: payload,
      );
      if (!saved || !mounted || !allowed) return;
      if (m.results.started) unawaited(m.results.refresh());
      context.pop();
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.payload?['errors'] is Map) {
        for (final entry in (e.payload!['errors'] as Map).entries) {
          final v = entry.value;
          errors[entry.key.toString()] = v is List && v.isNotEmpty
              ? v.first.toString()
              : v.toString();
        }
      }
      showError(errors.isNotEmpty ? errors.values.first : e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([m.c.w, m.c.w.auth]),
    builder: (context, _) {
      if (!allowed) {
        return MkPageBody(
          child: MkNotice(
            message: t('This action is unavailable for your account.'),
            tone: MkTone.danger,
          ),
        );
      }
      return PopScope(
        canPop: !busy,
        child: Column(
          children: [
            Expanded(
              child: MkPageBody(
                refreshApp: m.c.w.refresh,
                onRefresh: load,

                child: MkStack(
                  gap: MkSpace.sectionGap,
                  children: [
                    if (error != null)
                      KeyedSubtree(
                        key: alert,
                        child: MkNotice(message: error!, tone: MkTone.danger),
                      ),
                    if (!ready)
                      if (loading)
                        const MkLoadingState()
                      else
                        MkButton(label: t('Retry'), onPressed: load)
                    else
                      AbsorbPointer(
                        absorbing: busy,
                        child: MkSectionGrid(
                          minWidth: 320,
                          children: m.contacts
                              ? contact()
                              : m.catalog
                              ? publication()
                              : promotion(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (ready)
              MkFormActions(
                secondary: MkButton(
                  label: t('Cancel'),
                  variant: MkButtonVariant.cancel,
                  onPressed: busy ? null : () => context.pop(),
                ),
                primary: MkButton(
                  label: t(
                    m.catalog
                        ? 'Save publication'
                        : m.contacts
                        ? 'Save contact'
                        : editing
                        ? 'Save changes'
                        : flash
                        ? 'Save flash sale'
                        : 'Save coupon',
                  ),
                  busy: busy,
                  onPressed: busy || loading ? null : save,
                ),
              ),
          ],
        ),
      );
    },
  );
}
