part of 'settings.dart';

extension _Data on _SettingsState {
  Future<void> download() => run(() async {
    if (restricted) return;
    final saved = await downloadBusinessBackup(api, () => current);
    if (mounted && current && saved) {
      showMkSnackBar(context, 'Business backup saved.', tone: MkTone.success);
    }
  });
  Future<void> chooseFile() => run(() async {
    final file = await FilePicker.pickFile();
    if (file == null || !current) return;
    if ((await file.length() ?? 0) > 25600 * 1024) {
      throw const ApiException('Choose a backup up to 25 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 25600 * 1024 ||
        bytes.length < 2 ||
        bytes[0] != 31 ||
        bytes[1] != 139) {
      throw const ApiException('Choose a valid MKPOS backup file.');
    }
    if (!mounted || !current) return;
    backup = bytes;
    backupName = file.name;
    dirty = true;
  });
  Future<void> replaceData() async {
    final restore = section == 'restore';
    if (restore && restricted) return;
    final keyword = section.toUpperCase();
    if (restore && backup == null) {
      throw const ApiException('Choose a backup file.');
    }
    if (value('confirmation') != keyword) {
      throw ApiException('Type $keyword exactly.');
    }
    final pin = value('admin_pin');
    if (value('admin_pin_set') == '1' && pin.isEmpty) {
      throw const ApiException('Enter the admin PIN.');
    }
    final confirmed = await showMkConfirmation(
      context,
      title: restore ? 'Restore backup?' : 'Reset business data?',
      message:
          '${restore ? 'Replace' : 'Clear'} all operational records and shop settings for ${value('shop_name')}? Local drafts and the current cart will be cleared.',
      confirmLabel: restore ? 'Restore' : 'Reset',
      danger: true,
    );
    if (!confirmed || !current || (restore && restricted)) return;
    final workspace = w;
    final result = restore
        ? await api.restoreBackup(backupName!, backup!, pin)
        : await api.request(
            '/data/reset',
            method: 'POST',
            body: {'confirmation': keyword, 'admin_pin': pin},
            requestTimeout: const Duration(minutes: 2),
          );
    if (workspace.identity != scope) return;
    if (result is! Map || result['ok'] != true) {
      throw const ApiException('Check business data before trying again.');
    }
    if (!mounted || !current) {
      workspace.businessDataReplaced();
      return;
    }
    final count = result[restore ? 'records_restored' : 'records_cleared'];
    final messenger = ScaffoldMessenger.of(context);
    if (ModalRoute.of(context)?.isCurrent == true) context.go('/settings/data');
    w.businessDataReplaced();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (messenger.mounted) {
        showMkFeedback(
          messenger,
          '$count records ${restore ? 'restored' : 'cleared'}.',
          tone: MkTone.success,
        );
      }
    });
  }

  List<Widget> dataTools() => [
    if (restricted)
      const MkNotice(
        message: 'Backup download and restore require an active paid plan.',
      ),
    group('Business data', [
      row(
        MkIcons.checkCircle,
        'Database',
        original['ok'] == true ? 'Online MySQL' : 'Needs attention',
        null,
      ),
      row(MkIcons.database, 'Business records', value('total_records'), null),
      row(MkIcons.stack, 'Data version', value('schema_version'), null),
    ]),
    const MkNotice(
      message: 'Backups include operational records and shop settings. Accounts, passwords, roles and subscriptions are excluded.',
    ),
    panel('Back up your data', [
      MkButton(
        label: 'Download backup',
        busy: busy,
        onPressed: busy || restricted ? null : download,
      ),
    ], 'Keep a secure copy of business records and shop settings.'),
    panel('Restore backup', [
      action('Restore backup', restricted ? null : () => open('data/restore')),
    ], 'Restore data from a downloaded backup.'),
    panel('Start with a fresh business', [
      action('Reset business data', () => open('data/reset'), danger: true),
    ], 'Clear operational records and restore default shop settings.'),
    if (restricted) action('View Billing', () => context.go('/billing')),
  ];
  List<Widget> replacementForm() {
    final restore = section == 'restore';
    if (restore && restricted) {
      return [const MkNotice(message: 'Restore requires an active paid plan.')];
    }
    final keyword = section.toUpperCase();
    return [
      MkNotice(
        message:
            'This will ${restore ? 'replace' : 'clear'} operational records and shop settings for ${value('shop_name')}. Accounts, roles and subscriptions are preserved.',
        tone: MkTone.danger,
      ),
      if (restore)
        panel('Backup file', [
          action(backupName ?? 'Choose backup file', chooseFile),
          small('MKPOS backup · maximum 25 MB'),
        ]),
      panel('Confirm $section', [
        field('confirmation', 'Type $keyword to confirm'),
        if (value('admin_pin_set') == '1')
          field('admin_pin', 'Admin PIN', secret: true),
      ]),
    ];
  }
}
