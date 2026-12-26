part of 'settings.dart';

extension _Business on _SettingsState {
  Future<void> saveAccount() async {
    final name = value('name').trim(),
        email = value('email').trim(),
        password = value('password');
    if (name.isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ||
        value('current_password').isEmpty) {
      throw const ApiException('Enter your name, email and current password.');
    }
    if (password.isNotEmpty && password.characters.length < 8) {
      throw const ApiException(
        'Use at least eight characters for the new password.',
      );
    }
    if (password != value('password_confirmation')) {
      throw const ApiException('Passwords do not match.');
    }
    await w.auth.updateProfile({
      'name': name,
      'email': email,
      'current_password': value('current_password'),
      if (password.isNotEmpty) ...{
        'password': password,
        'password_confirmation': password,
      },
    });
    back('Account updated.');
  }

  Future<void> saveZone() async {
    if (value('timezone').isEmpty || original['options'] is! List) {
      throw const ApiException('Reload time zones before saving.');
    }
    final result = await api.request(
      '/settings/timezone',
      method: 'PUT',
      body: {
        'timezone': value('timezone'),
        'expected_timezone': original['timezone'],
      },
    );
    if (!mounted || !current) return;
    if (result is! Map || result['timezone'] != value('timezone')) {
      throw const ApiException('Time zone save could not be confirmed.');
    }
    await w.refresh();
    back('Business time zone saved.');
  }

  Future<void> logo(bool remove) => run(() async {
    final Object? result;
    if (remove) {
      if (!await showMkConfirmation(
            context,
            title: 'Remove shop logo?',
            message: 'The current logo will be removed immediately.',
            confirmLabel: 'Remove',
            danger: true,
          ) ||
          !current) {
        return;
      }
      result = await api.request('/settings/logo', method: 'DELETE');
    } else {
      const types = ['jpg', 'jpeg', 'png', 'webp'];
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: types,
      );
      if (file == null || !current) return;
      if (!types.contains(file.extension?.toLowerCase()) ||
          (await file.length() ?? 0) > 524288) {
        throw const ApiException(
          'Choose a JPG, PNG or WebP image up to 512 KB.',
        );
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > 524288) {
        throw const ApiException('Invalid logo or file too large.');
      }
      if (!mounted || !current) return;
      result = await api.uploadShopLogo('logo.${file.extension}', bytes);
    }
    if (!mounted || !current) return;
    if (result is! Map ||
        (!remove && result['receipt_logo_data_url'] == null)) {
      throw const ApiException('Logo change could not be confirmed.');
    }
    update('receipt_logo_data_url', result['receipt_logo_data_url']);
    await w.refresh();
    if (current) {
      redraw(
        () => notice = remove ? 'Shop logo removed.' : 'Shop logo updated.',
      );
    }
  });
  Widget logoPanel() {
    final url = value('receipt_logo_data_url');
    Widget image = const MkIcon(MkIcons.imageSquare);
    if (url.startsWith('data:image/')) {
      try {
        image = Image.memory(
          base64Decode(url.split(',').last),
          fit: BoxFit.contain,
          cacheWidth: 144,
          errorBuilder: (_, _, _) => const MkIcon(MkIcons.imageBroken),
        );
      } on FormatException {
        /* Show placeholder. */
      }
    }
    return MkStack(
      children: [
        Row(
          children: [
            SizedBox.square(dimension: 54, child: image),
            const SizedBox(width: 10),
            Expanded(
              child: MkStack(
                gap: 0,
                children: [
                  const MkLabel('Shop logo'),
                  small('JPG, PNG or WebP · maximum 512 KB'),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            action(url.isEmpty ? 'Upload' : 'Replace', () => logo(false)),
            if (url.isNotEmpty)
              action('Remove', () => logo(true), danger: true),
          ],
        ),
        small('Logo changes take effect immediately.'),
      ],
    );
  }

  String paymentValue() {
    final names = methods.map((e) => e.text.trim()).toList();
    if (names.isEmpty || names.any((s) => s.isEmpty || s.contains(','))) {
      throw const ApiException('Enter each payment method without commas.');
    }
    if (names.map((s) => s.toLowerCase()).toSet().length != names.length) {
      throw const ApiException('Each payment method must be unique.');
    }
    return names.join(',');
  }

  Future<void> chooseZone() async {
    final zones = <String>{
      value('timezone'),
      ...(original['options'] as List? ?? []).whereType<String>(),
    }..remove('');
    final zone = await showMkSheet<String>(
      context,
      title: 'Business time zone',
      layout: MkSheetLayout.picker,
      child: BusinessZonePicker(zones, value('timezone')),
    );
    if (current && zone != null) update('timezone', zone);
  }

  List<Widget> business() {
    switch (section) {
      case 'account':
        return [
          MkResponsiveColumns.form(
            primary: panel('Profile', [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    child: Text(
                      value('name').characters.firstOrNull?.toUpperCase() ??
                          'M',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MkStack(
                      gap: 0,
                      children: [
                        Text(
                          value('name'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        small(value('email')),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  MkBadge(widget.owner ? 'Owner' : 'Staff'),
                ],
              ),
              field('name', widget.owner ? 'Owner name' : 'Staff name'),
              field('email', 'Email address', type: TextInputType.emailAddress),
            ]),
            secondary: panel('Change password', [
              field('current_password', 'Current password', secret: true),
              field('password', 'New password', secret: true),
              field('password_confirmation', 'Confirm password', secret: true),
            ], 'Current password is required for every profile change.'),
          ),
          panel('Account deletion', [
            action(
              'Delete account',
              () => openAccountDeletion(context, w),
              danger: true,
            ),
            action('Request account deletion', deletionRequest),
          ]),
        ];
      case 'shop':
        return [
          panel('Business identity', [
            logoPanel(),
            field('shop_name', 'Shop name'),
            field('shop_address', 'Address', lines: 3),
            MkResponsiveColumns.inPanel(
              primary: field('shop_phone', 'Phone', type: TextInputType.phone),
              secondary: field('currency', 'Currency'),
            ),
          ], 'Used in the workspace and printed receipts.'),
        ];
      case 'timezone':
        return [
          panel(
            'Business time zone',
            [
              action(
                value('timezone').isEmpty
                    ? 'Choose time zone'
                    : value('timezone').replaceAll('_', ' '),
                chooseZone,
              ),
              small(
                'Dates, receipts, reports and opening hours use this time zone. Historical daily totals may shift between dates. Recorded times stay unchanged.',
              ),
              action(
                'Reload time zones',
                () => run(() async {
                  dirty = false;
                  await load();
                }),
              ),
            ],
            'Use one time zone across desktop and mobile. Asia/Yangon is the default.',
          ),
        ];
      case 'security':
        return [
          panel('PIN protection', [
            row(
              MkIcons.shieldCheck,
              value('admin_pin_set') == '1'
                  ? 'Admin PIN is set'
                  : 'Admin PIN is not set',
              'Protected deletes and stock changes require this PIN.',
              null,
            ),
          ]),
          panel('Update PIN', [
            field('admin_pin', 'New admin PIN', secret: true),
          ], 'Enter a new PIN for protected actions.'),
        ];
      case 'language':
        return [
          panel('Display language', [
            RadioGroup<String>(
              groupValue: value('language'),
              onChanged: (v) => update('language', v),
              child: const Column(
                children: [
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: 'en',
                    title: Text('English'),
                  ),
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: 'my',
                    title: Text('မြန်မာ'),
                  ),
                ],
              ),
            ),
          ], 'Choose the display language for your business.'),
        ];
      default:
        return [
          panel('Accepted methods', [
            for (final (i, c) in methods.indexed)
              Row(
                key: ObjectKey(c),
                children: [
                  const MkIcon(MkIcons.creditCard, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MkTextField(
                      label: 'Payment method ${i + 1}',
                      showLabel: false,
                      hint: 'Payment method ${i + 1}',
                      controller: c,
                      onChanged: (_) => dirty = true,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Remove ${c.text}'),
                    onPressed: methods.length == 1
                        ? null
                        : () => changeMethod(c),
                    icon: const MkIcon(MkIcons.delete, size: 19),
                  ),
                ],
              ),
            action('Add payment method', () => changeMethod(null)),
          ], 'These choices appear during checkout and payments.'),
        ];
    }
  }

  Future<void> deletionRequest() async {
    final session = w.auth.session!;
    final request =
        'Please delete my MKPOS account and associated personal data.\nAccount email: ${session.user['email']}\nBusiness: ${session.business['name']}\nPlease explain ownership verification and any records that must be retained. Please confirm when the request is processed.';
    final choice = await showMkSheet<String>(
      context,
      title: 'Request account deletion',
      child: MkStack(
        children: [
          small(
            'Copy this request and send it to support. Your account stays active until support verifies your identity and processes the request.',
          ),
          SelectableText(request),
          const MkSheetAction(
            value: 'copy',
            icon: MkIcons.copy,
            label: 'Copy request',
          ),
          const MkSheetAction(
            value: 'support',
            icon: MkIcons.headset,
            label: 'Contact support',
          ),
          const MkSheetAction(
            value: 'public',
            icon: MkIcons.arrowSquareOut,
            label: 'Public account-deletion page',
          ),
        ],
      ),
    );
    if (!mounted || !current) return;
    if (choice == 'copy') {
      await Clipboard.setData(ClipboardData(text: request));
      if (mounted && current) redraw(() => notice = 'Request copied.');
    }
    if (choice == 'support') await open('about');
    if (choice == 'public') {
      await external(api.config.apiUrl.resolve('mobile/account-deletion'));
    }
  }

  Future<void> external(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted && current) {
      showMkSnackBar(
        context,
        'Could not open this link on your device.',
        tone: MkTone.danger,
      );
    }
  }

  List<Widget> about() {
    final support = <Widget>[];
    void link(IconData icon, String name, String detail, Uri uri) =>
        support.add(row(icon, name, detail, () => external(uri)));
    if (value('email').isNotEmpty) {
      link(
        MkIcons.envelope,
        'Email',
        value('email'),
        Uri(scheme: 'mailto', path: value('email')),
      );
    }
    for (final key in ['phone_numbers', 'viber_numbers']) {
      for (final number in (original[key] as List? ?? []).whereType<String>()) {
        final tel = number.replaceAll(RegExp('[^0-9+]'), '');
        if (key == 'phone_numbers') {
          link(MkIcons.phone, 'Phone', number, Uri(scheme: 'tel', path: tel));
        } else {
          link(
            MkIcons.chatText,
            'Viber',
            number,
            Uri(
              scheme: 'viber',
              host: 'chat',
              queryParameters: {
                'number': tel.replaceFirst(RegExp('^0'), '+95'),
              },
            ),
          );
        }
      }
    }
    for (final key in ['telegram_url', 'community_url']) {
      final url = Uri.tryParse(value(key));
      if (url != null && url.scheme == 'https' && url.host.isNotEmpty) {
        link(
          MkIcons.globe,
          key == 'telegram_url' ? 'Telegram' : 'Community',
          value(key),
          url,
        );
      }
    }
    return [
      const MkPanel(
        title: mkAppName,
        subtitle: 'Version 1.0.0',
        child: MkLabel('Mobile workspace'),
      ),
      group('App information', [
        row(MkIcons.deviceMobile, 'Application', mkAppName, null),
        row(MkIcons.info, 'Version', '1.0.0', null),
        row(MkIcons.devices, 'Mode', 'Laravel Online POS', null),
        row(
          MkIcons.database,
          'Data location',
          'Configured Laravel server',
          null,
        ),
      ]),
      row(
        MkIcons.arrowSquareOut,
        LegalPage.center.label,
        mkAppName,
        () => openLegalPage(context, LegalPage.center),
      ),
      if (support.isNotEmpty) group('Support', support),
    ];
  }
}

class BusinessZonePicker extends StatefulWidget {
  const BusinessZonePicker(this.zones, this.selected, {super.key});
  final Set<String> zones;
  final String selected;
  @override
  State<BusinessZonePicker> createState() => _BusinessZonePickerState();
}

class _BusinessZonePickerState extends State<BusinessZonePicker> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.zones
        .where(
          (s) => s
              .replaceAll('_', ' ')
              .toLowerCase()
              .contains(search.text.toLowerCase().trim()),
        )
        .toList();
    return MkSearchList.builder(
      localShortcut: true,
      search: MkSearchField(
        controller: search,
        label: 'Search time zones',
        onChanged: (_) => setState(() {}),
      ),
      itemCount: rows.isEmpty ? 1 : rows.length,
      itemBuilder: (_, i) => rows.isEmpty
          ? (search.text.trim().isNotEmpty
                ? MkEmptyState.filtered(
                    title: 'No time zones found',
                    message: 'Try another city or region.',
                    icon: MkIcons.globe,
                    clearLabel: 'Clear search',
                    onClear: () => setState(search.clear),
                  )
                : const MkEmptyState(
                    title: 'No time zones available',
                    message: 'Check your time zone settings.',
                    icon: MkIcons.globe,
                  ))
          : MkSheetAction(
              value: rows[i],
              label: rows[i].replaceAll('_', ' '),
              selected: rows[i] == widget.selected,
              icon: MkIcons.globe,
            ),
    );
  }
}
