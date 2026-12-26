part of 'admin.dart';

final _cashier = _legacyRoleActions['sell']!.toSet();

class AccessForm extends StatefulWidget {
  final AdminController c;
  final List<String> parts;
  const AccessForm(this.c, this.parts, {super.key});
  @override
  State<AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<AccessForm> {
  AdminController get c => widget.c;
  bool get role => widget.parts[1] == 'roles';
  bool get password => widget.parts.last == 'password';
  bool get editing => widget.parts.last != 'new';
  String get path =>
      '/${widget.parts[1]}${editing ? '/${widget.parts[2]}' : ''}';
  final name = TextEditingController(),
      email = TextEditingController(),
      secret = TextEditingController(),
      confirm = TextEditingController();
  final scroll = ScrollController();
  final selected = <String>{};
  final errors = <String, String>{};
  List<AdminRow> catalog = [];
  bool legacy = false;
  int? roleId;
  String? roleName, failure;
  bool active = true, loading = true, saving = false, uncertain = false;
  late final roles = PagedController(
    fetch: (q) => c.read('/roles?${Uri(queryParameters: q).query}'),
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).removeCurrentSnackBar();
    });
    load();
  }

  @override
  void dispose() {
    for (final controller in [name, email, secret, confirm]) {
      controller.dispose();
    }
    roles.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failure = null;
    });
    try {
      if (role) {
        final data = await c.read('/roles?limit=1&offset=0');
        final result = _roleCatalog(data);
        catalog = result.actions;
        legacy = result.legacy;
        if (catalog.isEmpty) {
          throw const ApiException('No assignable permissions were returned.');
        }
      } else if (!password) {
        await roles.reload();
        if (roles.error != null) throw ApiException(roles.error!);
      }
      if (!mounted) return;
      if (editing) {
        final row = await c.read(path);
        if (!mounted) return;
        if (row['id'].toString() != widget.parts[2]) {
          throw const ApiException('Invalid record.');
        }
        name.text = row['name'] ?? '';
        if (role) {
          final grants = _expandRolePermissions(
            (row['permissions'] as List).cast<String>(),
          );
          if (!catalog.map((p) => p['id']).toSet().containsAll(grants)) {
            throw const ApiException(
              'This role contains permissions unavailable on this server. Update the server before editing.',
            );
          }
          selected
            ..clear()
            ..addAll(grants);
        } else {
          email.text = row['email'] ?? '';
          active = row['is_active'] == true;
          roleId = row['access_role_id'];
          roleName = row['access_role']?['name'];
        }
      }
    } catch (e) {
      failure = _error(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> chooseRole() async {
    final result = await showMkSheet<AdminRow>(
      context,
      title: 'Select a role',
      layout: MkSheetLayout.picker,
      child: _PagedRows(
        roles,
        empty: const MkEmptyState(
          title: 'No roles yet',
          message: 'Create a role before assigning staff.',
          icon: MkIcons.manageAccount,
        ),
        (r) => MkSheetAction(
          value: r,
          label: r['name'],
          literal: true,
          selected: r['id'] == roleId,
          icon: MkIcons.customers,
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        roleId = result['id'];
        roleName = result['name'];
        errors.remove('access_role_id');
      });
    }
  }

  Set<String> presetKeys(String label) => catalog
      .map((p) => p['id'] as String)
      .where(
        (id) =>
            id.contains('.') && (label == 'Manager' || _cashier.contains(id)),
      )
      .toSet();
  void preset(String label) {
    setState(() {
      if (['', 'Cashier', 'Manager'].contains(name.text.trim())) {
        name.text = label;
      }
      selected
        ..clear()
        ..addAll(presetKeys(label));
      errors.clear();
    });
  }

  void toggle(String id) {
    final resource = id.split('.').first;
    setState(() {
      errors.remove('permissions');
      if (selected.remove(id)) {
        if (id.endsWith('.view')) {
          selected.removeWhere(
            (p) =>
                p.startsWith('$resource.') &&
                !{'sales.create', 'sales.receipt'}.contains(p),
          );
        }
      } else {
        selected.add(id);
        if (id != 'sales.create' &&
            {
              'create',
              'update',
              'delete',
              'adjust_stock',
              'import',
              'export',
            }.contains(id.split('.').last) &&
            catalog.any((p) => p['id'] == '$resource.view')) {
          selected.add('$resource.view');
        }
      }
    });
  }

  Future<void> save() async {
    if (saving || uncertain) return;
    FocusScope.of(context).unfocus();
    errors.clear();
    if (!password && name.text.trim().isEmpty) {
      errors['name'] = role
          ? 'Role name is required.'
          : 'Staff name is required.';
    }
    if (role && selected.isEmpty) {
      errors['permissions'] = 'Allow at least one action.';
    }
    if (!role && !password) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.text.trim())) {
        errors['email'] = 'Enter a valid email address.';
      }
      if (roleId == null) errors['access_role_id'] = 'Select a role.';
    }
    if (!role && (!editing || password)) {
      if (secret.text.characters.length < 8) {
        errors['password'] = 'Use at least eight characters.';
      }
      if (secret.text != confirm.text) {
        errors['password_confirmation'] = 'Passwords do not match.';
      }
    }
    setState(() => saving = errors.isEmpty);
    if (!saving) {
      scroll.jumpTo(0);
      return;
    }
    try {
      final ok = await c.write(
        context,
        password ? '$path/password' : path,
        editing ? 'PUT' : 'POST',
        {
          if (!password) 'name': name.text.trim(),
          if (role) 'permissions': selected.toList(),
          if (!role && !password) ...{
            'email': email.text.trim().toLowerCase(),
            'access_role_id': roleId,
            'is_active': active,
          },
          if (!role && (password || !editing)) ...{
            'password': secret.text,
            'password_confirmation': confirm.text,
          },
        },
      );
      if (ok && mounted && ModalRoute.of(context)!.isCurrent) {
        context.pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.payload?['errors'] is Map) {
        (e.payload!['errors'] as Map).forEach(
          (k, v) => errors[k.toString().split('.').first] = v is List
              ? v.first.toString()
              : v.toString(),
        );
      }
      if (legacy && errors.containsKey('permissions')) {
        errors['general'] = 'The server rejected individual permissions. Update the server to save this role.';
        errors.remove('permissions');
        scroll.jumpTo(0);
        return;
      }
      uncertain =
          !editing &&
          (e is! ApiException || e.status == null || e.status! >= 500);
      errors['general'] = uncertain
          ? 'Save unconfirmed. Check Access before trying again.'
          : _error(e);
      scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget input(
    String label,
    String key,
    TextEditingController controller,
    String hint,
  ) => MkPanel(
    child: MkTextField(
      key: ValueKey('access-$key'),
      label: label,
      controller: controller,
      inputFormatters: role ? [LengthLimitingTextInputFormatter(100)] : null,
      onChanged: role && errors.containsKey('name')
          ? (_) => setState(() => errors.remove('name'))
          : null,
      hint: hint,
      stackedLabel: true,
      error: errors[key],
      enabled: !saving,
      keyboardType: key == 'email' ? TextInputType.emailAddress : null,
      suffix: role
          ? null
          : ValueListenableBuilder(
              valueListenable: controller,
              builder: (_, v, _) => v.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: context.tr('Clear $label'),
                      onPressed: controller.clear,
                      icon: const MkIcon(MkIcons.xCircle, size: 18),
                    ),
            ),
    ),
  );
  List<Widget> permissions() {
    final groups = <String, List<AdminRow>>{};
    for (final p in catalog) {
      (groups[p['resource'] ?? p['id']] ??= []).add(p);
    }
    return [
      input('Role name *', 'name', name, 'e.g. Store manager'),

      MkPanel(
        title: 'Recommended roles',
        child: MkStack(
          children: [
            _small(
              context,
              'Choosing a preset replaces the current checks. You can adjust them below.',
            ),
            LayoutBuilder(
              builder: (context, box) {
                final cards = [
                  presetCard(
                    'Manager',
                    'All assignable business permissions, including delete.',
                  ),
                  presetCard(
                    'Cashier',
                    'Checkout, receipt printing and creating customers.',
                  ),
                ];
                if (box.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18) {
                  return MkStack(children: cards);
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards.first),
                      const SizedBox(width: MkSpace.sm),
                      Expanded(child: cards.last),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
      _name(context, 'Resource permissions *'),
      _small(
        context,
        'Choose View, Create, Edit and Delete for all records in this business. Protected actions still require the admin PIN.',
      ),
      if (legacy && errors['permissions'] == null)
        const MkNotice(
          message: 'This server lists modules only. Saving individual actions may require a server update.',
        ),
      if (errors['permissions'] != null)
        MkNotice(message: errors['permissions']!, tone: MkTone.danger),
      MkSectionGrid(
        minWidth: 360,
        children: [for (final rows in groups.values) permissionCard(rows)],
      ),
      const MkNotice(
        message: 'Billing, access and settings are managed by the shop owner.',
      ),
    ];
  }

  Widget presetCard(String label, String description) {
    final permissions = presetKeys(label);
    final chosen =
        permissions.isNotEmpty &&
        selected.length == permissions.length &&
        selected.containsAll(permissions);
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(MkRadius.control);
    return Semantics(
      selected: chosen,
      button: true,
      child: Material(
        color: chosen ? colors.primaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: chosen ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: saving || permissions.isEmpty ? null : () => preset(label),
          child: Padding(
            padding: const EdgeInsets.all(MkSpace.sm),
            child: MkStack(
              gap: MkSpace.xs,
              children: [
                Row(
                  children: [
                    Expanded(child: _name(context, label)),
                    if (chosen)
                      MkIcon(MkIcons.check, size: 18, color: colors.primary),
                  ],
                ),
                _small(context, description),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget permissionCheck(
    String id,
    String resource,
    String label,
    bool? value,
    VoidCallback change, {
    bool group = false,
  }) {
    return MergeSemantics(
      child: InkWell(
        onTap: saving ? null : change,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppLayout.touchTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 22,
                child: Checkbox(
                  key: ValueKey('permission-$id'),
                  semanticLabel: context.tr(resource),
                  tristate: group,
                  value: value,
                  onChanged: saving ? null : (_) => change(),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: MkSpace.sm),
              Flexible(
                child: MkLabel(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget permissionCard(List<AdminRow> rows) {
    final keys = rows.map((p) => p['id'] as String).toSet();
    final label = rows.first['resource_label'] ?? rows.first['label'];
    final resource = rows.first['resource'] ?? rows.first['id'];
    final all = selected.containsAll(keys);
    final partial = !all && keys.any(selected.contains);
    return MkPanel(
      child: MkStack(
        gap: 0,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MkSpace.sm,
            children: [
              _name(context, label),
              permissionCheck(
                '$resource.all',
                label,
                'Check all',
                partial ? null : all,
                () {
                  setState(() {
                    errors.remove('permissions');
                    if (all) {
                      selected.removeAll(keys);
                    } else {
                      selected.addAll(keys);
                    }
                  });
                },
                group: true,
              ),
            ],
          ),
          Wrap(
            spacing: 16,
            children: [
              for (final row in rows)
                permissionCheck(
                  row['id'],
                  label,
                  row['action_label'],
                  selected.contains(row['id']),
                  () => toggle(row['id']),
                ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> staffFields() => [
    if (password)
      MkPanel(
        child: MkStack(
          children: [
            Text(name.text, style: Theme.of(context).textTheme.titleSmall),
            Text(email.text, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      )
    else ...[
      input('Name *', 'name', name, 'Enter staff name'),
      input('Email *', 'email', email, 'Enter email address'),
      MkPanel(
        child: MkStack(
          children: [
            _name(context, 'Role *'),
            if (roles.items.isEmpty)
              const MkNotice(message: 'Create a role before adding staff.')
            else
              MkButton(
                label: roleName ?? 'Select a role',
                literal: roleName != null,
                variant: MkButtonVariant.secondary,
                trailing: const MkIcon(MkIcons.expand),
                onPressed: chooseRole,
              ),
            if (errors['access_role_id'] != null)
              MkNotice(message: errors['access_role_id']!, tone: MkTone.danger),
          ],
        ),
      ),
      MkPanel(
        title: 'Status *',
        child: MkStack(
          gap: MkSpace.labelGap,
          children: [
            Row(
              children: [
                Switch(
                  value: active,
                  onChanged: (v) => setState(() => active = v),
                ),
                MkLabel(active ? 'Active' : 'Inactive'),
              ],
            ),
            _small(
              context,
              'Active staff can sign in and access their assigned features.',
            ),
          ],
        ),
      ),
    ],
    if (editing && !password)
      MkPanel(
        title: 'Reset password',
        child: MkButton(
          label: 'Set a new password',
          variant: MkButtonVariant.secondary,
          icon: MkIcons.key,
          onPressed: () => context.push('/access$path/password'),
        ),
      )
    else ...[
      MkPanel(
        child: MkPasswordField(
          label: password ? 'New password *' : 'Password *',
          stackedLabel: true,
          newPassword: true,
          controller: secret,
          error: errors['password'],
          help: 'Minimum eight characters.',
        ),
      ),
      MkPanel(
        child: MkPasswordField(
          label: 'Confirm password *',
          stackedLabel: true,
          newPassword: true,
          controller: confirm,
          error: errors['password_confirmation'],
        ),
      ),
    ],
  ];
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: MkSpace.pagePadding,
        child: MkLoadingState(),
      );
    }
    if (failure != null) {
      return MkPageBody(
        child: MkStack(
          children: [
            MkNotice(message: failure!, tone: MkTone.danger),
            MkButton(label: 'Try again', onPressed: load),
          ],
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: MkRefreshIndicator(
            onRefresh: c.w.refresh,
            child: SingleChildScrollView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: MkSpace.pagePadding,
              child: IgnorePointer(
                ignoring: saving,
                child: MkStack(
                  children: [
                    if (errors['general'] != null)
                      MkNotice(
                        message: errors['general']!,
                        tone: MkTone.danger,
                      ),
                    if (role)
                      ...permissions()
                    else
                      MkSectionGrid(minWidth: 320, children: staffFields()),
                  ],
                ),
              ),
            ),
          ),
        ),
        MkFormActions(
          secondary: MkButton(
            label: 'Cancel',
            variant: MkButtonVariant.cancel,
            onPressed: saving ? null : () => context.pop(),
          ),
          primary: ValueListenableBuilder(
            valueListenable: name,
            builder: (_, value, _) {
              final incomplete =
                  role && (value.text.trim().isEmpty || selected.isEmpty);
              return MkButton(
                label: password
                    ? 'Reset password'
                    : editing
                    ? 'Save changes'
                    : role
                    ? 'Create role'
                    : 'Create staff',
                busy: saving,
                onPressed: saving || uncertain || incomplete ? null : save,
              );
            },
          ),
        ),
      ],
    );
  }
}
