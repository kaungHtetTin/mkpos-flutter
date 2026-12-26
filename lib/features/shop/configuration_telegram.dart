part of 'shop_configuration.dart';

extension _TelegramConfiguration on _ConfigurationState {
  void groupSearch(String text) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      if (!active) return;
      search = text.trim();
      rows.clear();
      nextPage(reset: true);
    });
  }

  List<Widget> limits() => [
    field('daily_limit', 'Daily limit', max: 5, numeric: true, required: true),
    field(
      'per_user_limit',
      'Per-user limit',
      max: 3,
      numeric: true,
      required: true,
    ),
  ];
  void validateLimits() {
    for (final (k, max) in [('daily_limit', 10000), ('per_user_limit', 500)]) {
      final n = int.tryParse(value(k));
      if (n == null || n < 1 || n > max) {
        errors[k] = "${t('Enter a number from 1 to')} $max";
      }
    }
    if (errors.isNotEmpty) throw ApiException(errors.values.first);
  }

  Future<void> saveGroup() => run(() async {
    validateLimits();
    final create = sub.endsWith('/new');
    final id = int.tryParse(value('chat_id'));
    if (id == null || id >= 0 || id < -4503599627370495) {
      throw ApiException(t('Enter a negative Telegram group ID.'));
    }
    final result = await request(
      create ? '$_telegram/groups' : endpoint,
      method: create ? 'POST' : 'PUT',
      body: {
        for (final k in ['version', 'title', 'status']) k: form[k],
        'chat_id': id,
        for (final k in ['daily_limit', 'per_user_limit'])
          k: int.parse(value(k)),
        for (final k in ['reply_mentions', 'reply_to_bot'])
          k: shopFlag(form[k]),
      },
    );
    back(result['group']);
  });
  List<Widget> groupEditor() => [
    panel('Telegram group', [
      field('title', 'Group title', required: true),
      field(
        'chat_id',
        'Group ID',
        required: true,
        locked: !sub.endsWith('/new'),
        numeric: true,
        max: 17,
      ),
      select('status', 'Status', const {
        'pending': 'Pending',
        'approved': 'Approved',
        'disabled': 'Disabled',
      }),
      toggle('reply_mentions', 'Reply to mentions'),
      toggle('reply_to_bot', 'Reply to messages sent in reply to the bot'),
    ]),
    panel('Reply limits', limits()),
  ];
  Future<void> telegramCommand(String action) async {
    if (action == 'register' &&
        replaceHook &&
        !await confirm(
          'Replace webhook',
          'The existing webhook for this bot will stop receiving updates.',
          'Replace webhook',
        )) {
      return;
    }
    if (!active) return;
    await run(() async {
      if (action == 'save') validateLimits();
      final result = await request(
        action == 'save' ? _telegram : '$_telegram/$action',
        method: action == 'save' ? 'PUT' : 'POST',
        body: {
          if (action != 'test') 'version': form['version'],
          if (action == 'register') 'replace_existing': replaceHook,
          if (action == 'save') ...{
            'enabled': shopFlag(form['enabled']),
            'groups_enabled': shopFlag(form['groups_enabled']),
            if (value('bot_token').trim().isNotEmpty)
              'bot_token': value('bot_token').trim(),
            for (final k in ['daily_limit', 'per_user_limit'])
              k: int.parse(value(k)),
          },
        },
      );
      if (action == 'test') {
        connection = _map(result['connection']);
        notice = t('Telegram connection verified.');
        return;
      }
      data = result;
      dirty = replaceHook = false;
      connection.clear();
      initAi();
      fields['bot_token']?.clear();
      notice = t(
        action == 'save'
            ? 'Telegram settings saved.'
            : 'Telegram webhook registered.',
      );
      if (action == 'save') await nextPage(reset: true);
    });
  }

  List<Widget> telegram() {
    final configured = shopFlag(form['token_configured']),
        available = !dirty && configured;
    return [
      panel('Telegram bot', [
        field(
          'bot_token',
          configured ? 'Replace bot token' : 'Bot token',
          secret: true,
          max: 256,
        ),
        toggle('enabled', 'Enable Telegram replies'),
        toggle('groups_enabled', 'Enable replies in approved groups'),
        ...limits(),
        hint(
          'Use a dedicated bot for this shop. The saved token stays hidden. Save settings before testing or registering.',
        ),
        button('Save settings', () => telegramCommand('save'), primary: true),
      ], icon: MkIcons.send),
      panel('Connection and webhook', [
        if (value('bot_username').isNotEmpty)
          heading("@${value('bot_username')}"),
        hint(
          form['registered_at'] == null
              ? 'Webhook not registered'
              : 'Webhook registered',
        ),
        if (value('webhook_url').isNotEmpty)
          SelectableText(value('webhook_url')),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('Replace an existing webhook for this bot')),
          value: replaceHook,
          onChanged: busy || !available
              ? null
              : (v) => update(() {
                  replaceHook = v == true;
                }),
        ),
        button(
          'Test connection',
          available ? () => telegramCommand('test') : null,
        ),
        button(
          'Register webhook',
          available ? () => telegramCommand('register') : null,
        ),
        if (connection.isNotEmpty)
          hint(
            "@${connection['bot_username']} · ${t(shopFlag(connection['can_join_groups']) ? 'Bot can join groups' : 'Enable groups in BotFather')}",
          ),
        hint(
          'In groups, reply to the bot or use /help@your_bot. Enable group joining in BotFather.',
        ),
        hint(
          'Guest checkout is available in private chat. Account linking is optional for account orders. Group chats never show private orders.',
        ),
      ]),
      panel('Telegram groups', [
        button(
          'Add group',
          configured ? () => open('$path/groups/new') : null,
          icon: MkIcons.add,
        ),

        hint(
          'Add your bot to a group to discover it here, then approve that group. Each group has its own limits.',
        ),
      ]),
    ];
  }

  Widget telegramGroups() => MkRefreshIndicator(
    onRefresh: () async {
      await Future.wait([c.w.refresh(), load()]);
    },
    child: MkSearchList.separated(
      key: PageStorageKey(path),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        MkSpace.pageEdge,
        4,
        MkSpace.pageEdge,
        12,
      ),
      beforeSearch: MkStack(
        gap: MkSpace.sectionGap,
        children: [
          if (notice != null) MkNotice(message: notice!, tone: MkTone.success),
          ...telegram(),
        ],
      ),
      search: MkSearchField(
        controller: query,
        label: t('Search groups'),
        maxLength: 120,
        onChanged: groupSearch,
        onClear: () => groupSearch(''),
      ),
      itemCount: rows.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: MkSpace.listGap),
      itemBuilder: (context, i) {
        if (i == rows.length) return historyFooter();
        final r = rows[i];
        return MkPanel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: heading(r['title'] ?? ''),
            subtitle: hint(
              "${r['chat_id']} · ${r['status']}\n${t(shopFlag(r['is_member']) ? 'Member' : 'Bot is not a member')} · ${r['daily_limit']} / ${r['per_user_limit']}",
            ),
            trailing: const MkIcon(MkIcons.chevronRight),
            onTap: () => open("$path/groups/${r['id']}"),
          ),
        );
      },
    ),
  );
}
