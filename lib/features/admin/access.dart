part of 'admin.dart';

class AccessScreen extends StatefulWidget {
  const AccessScreen(this.c, {super.key});
  final AdminController c;
  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen> {
  AdminController get c => widget.c;
  String? notice;
  bool staff = false, deleting = false;
  late final roles = PagedController(fetch: (q) => fetch('roles', q));
  late final people = PagedController(fetch: (q) => fetch('staff', q));
  List<AdminRow> catalog = [];
  String get noun => staff ? 'staff' : 'role';
  String get path => staff ? 'staff' : 'roles';
  @override
  void initState() {
    super.initState();
    roles.reload();
    people.reload();
  }

  Future<AdminRow> fetch(String path, Map<String, String> q) async {
    final data = await c.read('/$path?${Uri(queryParameters: q).query}');
    if (path == 'roles' && mounted && q['offset'] == '0') {
      catalog = _roleCatalog(data).actions;
    }
    return data;
  }

  @override
  void dispose() {
    roles.dispose();
    people.dispose();
    super.dispose();
  }

  Future<void> refresh({bool metadata = true}) async {
    if (metadata) await c.w.refresh();
    if (!mounted || !_available(c.w, false)) return;
    await Future.wait([roles.refreshLoaded(), people.refreshLoaded()]);
  }

  Future<void> open(String suffix) async {
    setState(() => notice = null);
    final saved = await context.push<bool>('/access/$path/$suffix');
    if (mounted && saved == true) {
      setState(
        () => notice = suffix.endsWith('password')
            ? 'Password updated.'
            : staff
            ? 'Staff account saved.'
            : 'Role saved.',
      );
      await refresh(metadata: false);
    }
  }

  Future<void> actions(AdminRow item) async {
    final name = item['name'], id = item['id'];
    final choice = await showMkSheet<String>(
      context,
      title: staff ? 'Staff actions' : 'Role actions',
      layout: MkSheetLayout.menu,
      child: Column(
        children: [
          Padding(
            padding: MkSpace.pagePadding,
            child: Text(name, style: Theme.of(context).textTheme.titleSmall),
          ),
          MkSheetAction(
            value: 'edit',
            label: 'Edit',
            subtitle: staff
                ? 'Update staff information and role'
                : 'Update role access',
            icon: MkIcons.edit,
          ),
          if (staff)
            const MkSheetAction(
              value: 'password',
              label: 'Reset password',
              subtitle: 'Set a new password for this login',
              icon: MkIcons.key,
            ),
          const Divider(height: 1),
          MkSheetAction(
            value: 'delete',
            label: 'Delete',
            destructive: true,
            subtitle: staff
                ? 'Permanently remove this login'
                : 'Only roles without assigned staff',
            icon: MkIcons.delete,
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice != 'delete') return open('$id/$choice');
    if (!staff && saleNumber(item['staff_count']) > 0) {
      setState(() => notice = 'Reassign staff before deleting this role.');
      return;
    }
    final subject = staff ? 'staff account' : 'role';
    if (!await showMkConfirmation(
          context,
          title: 'Delete $subject?',
          message: staff
              ? 'Permanently remove the login for $name?'
              : 'Remove $name from access control?',
          confirmLabel: 'Delete $subject',
          danger: true,
        ) ||
        !mounted ||
        deleting) {
      return;
    }
    setState(() => deleting = true);
    try {
      if (await c.write(context, '/$path/$id', 'DELETE', {}) && mounted) {
        await refresh(metadata: false);
      }
    } catch (e) {
      if (mounted) showMkSnackBar(context, _error(e));
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }

  String group(String id) => switch (id.split('.').first) {
    'sell' ||
    'products' ||
    'price_types' ||
    'purchases' ||
    'sales' => 'Operations',
    'customers' || 'suppliers' => 'Contacts',
    'expenses' ||
    'reports' ||
    'transactions' ||
    'customer_payments' ||
    'supplier_payments' => 'Finance',
    _ => 'My Shop',
  };
  Widget card(AdminRow item, bool isStaff, {bool owner = false}) {
    final name = owner && !isStaff
        ? context.tr('Owner')
        : (item['name'] ?? '').toString();
    final permissions = _expandRolePermissions(
      (item['permissions'] as List? ?? []).whereType<String>(),
    );
    final labels = owner
        ? ['Operations', 'Contacts', 'Finance', 'Settings']
        : permissions.length <= 3
        ? [
            for (final p in catalog)
              if (permissions.contains(p['id'])) p['label'].toString(),
          ]
        : permissions.map(group).toSet().toList();
    final active = owner || item['is_active'] == true;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e.characters.first)
        .join()
        .toUpperCase();
    return MkPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          isStaff
              ? CircleAvatar(
                  radius: 18,
                  child: Text(
                    initials,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                )
              : _mark(context, owner ? MkIcons.medal : MkIcons.customers),
          const SizedBox(width: 10),
          Expanded(
            child: MkStack(
              gap: MkSpace.labelGap,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                _small(
                  context,
                  isStaff
                      ? item['email'] ?? ''
                      : owner
                      ? 'Full access to all features'
                      : "${item['staff_count'] ?? 0} staff / ${permissions.length} permissions",
                ),
                Wrap(
                  spacing: MkSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    if (isStaff) ...[
                      MkBadge(
                        active ? 'Active' : 'Inactive',
                        tone: active ? MkTone.success : MkTone.neutral,
                      ),
                      if (owner) const MkBadge('You'),
                      MkBadge(
                        owner
                            ? 'Owner'
                            : item['access_role']?['name'] ?? 'No role',
                        literal: !owner && item['access_role']?['name'] != null,
                      ),
                      if (owner) const MkBadge('Protected'),
                    ] else ...[
                      if (owner) ...[
                        const MkBadge('You'),
                        const MkBadge('Protected', tone: MkTone.success),
                      ],
                      for (final label in labels) MkBadge(label),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (!owner)
            IconButton(
              tooltip: context.tr(
                "Actions for ${isStaff ? 'staff' : 'role'} $name",
              ),
              onPressed: deleting ? null : () => actions(item),
              icon: const MkIcon(MkIcons.more),
            ),
        ],
      ),
    );
  }

  Widget directory(bool employees) => _PagedRows(
    employees ? people : roles,
    (r) => card(r, employees),
    empty: MkEmptyState(
      title: employees ? 'No staff yet' : 'No custom roles yet',
      icon: employees ? MkIcons.customers : MkIcons.manageAccount,
      message: employees && roles.items.isEmpty
          ? 'Create a role before adding staff.'
          : employees
          ? 'Add staff to give your team access to the shop.'
          : 'Create a role to choose what staff can do.',
      action: employees && roles.items.isEmpty
          ? null
          : MkButton(
              label: employees ? 'New staff' : 'New role',
              onPressed: deleting ? null : () => open('new'),
            ),
    ),
    refresh: refresh,
    header: Padding(
      padding: const EdgeInsets.only(bottom: MkSpace.sm),
      child: MkStack(
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const MkIcon(MkIcons.lockKey, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MkStack(
                      gap: MkSpace.labelGap,
                      children: [
                        _name(
                          context,
                          employees
                              ? 'Manage staff and assigned roles.'
                              : 'Only the shop owner can manage access.',
                        ),
                        if (!employees)
                          _small(context, 'Your account has full permissions.'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          card(
            Map<String, dynamic>.from(c.w.auth.session?.user ?? {}),
            employees,
            owner: true,
          ),
          if (employees &&
              people.items.isNotEmpty &&
              roles.exhausted &&
              roles.items.isEmpty)
            const MkNotice(message: 'Create a role before adding staff.'),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: roles,
    builder: (_, _) => Stack(
      children: [
        Column(
          children: [
            MkSectionTabs(
              labels: const ['Roles', 'Staff'],
              initialIndex: staff ? 1 : 0,
              onTap: (i) => setState(() {
                notice = null;
                staff = i == 1;
              }),
            ),
            if (notice != null)
              Padding(
                padding: MkSpace.pagePadding,
                child: MkNotice(
                  message: notice!,
                  onDismiss: () => setState(() => notice = null),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: staff ? 1 : 0,
                children: [directory(false), directory(true)],
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: MkToolbarItem(
            action: true,
            child: MkAddButton(
              tooltip: context.tr('New $noun'),
              onPressed: deleting || (staff && roles.items.isEmpty)
                  ? null
                  : () => open('new'),
            ),
          ),
        ),
      ],
    ),
  );
}
