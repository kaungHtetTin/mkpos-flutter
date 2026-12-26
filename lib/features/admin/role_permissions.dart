part of 'admin.dart';

// Never turn an individual action back into a module-wide grant on save.
Set<String> _expandRolePermissions(Iterable<String> ids) => {
  for (final id in ids) ...(_legacyRoleActions[id] ?? [id]),
};

AdminRow _roleAction(String id, [AdminRow? row]) {
  final [resource, action] = id.split('.');
  final resourceLabel =
      row?['resource_label'] ?? _roleResources[resource]?.$1 ?? resource;
  final actionLabel = row?['action_label'] ?? _actionLabels[action] ?? action;
  return {
    'id': id,
    'resource': resource,
    'resource_label': resourceLabel,
    'action_label': actionLabel,
    'label': row?['label'] ?? '$resourceLabel - $actionLabel',
  };
}

({List<AdminRow> actions, bool legacy}) _roleCatalog(AdminRow data) {
  final catalog = _rows(data['permission_catalog']);
  final modules = _rows(data['modules']);
  for (final rows in [catalog, modules]) {
    final actions = <AdminRow>[
      for (final row in rows)
        if (row['id'] case final String id when id.split('.').length == 2)
          _roleAction(id, row),
    ];
    // A server can intentionally offer a subset. Never supplement that list.
    if (actions.isNotEmpty) return (actions: actions, legacy: false);
  }

  final available = _expandRolePermissions([
    for (final row in [...catalog, ...modules])
      if (row['id'] is String) row['id'] as String,
  ]);
  return (
    actions: [
      for (final entry in _roleResources.entries)
        for (final action in entry.value.$2)
          if (available.contains('${entry.key}.$action'))
            _roleAction('${entry.key}.$action'),
    ],
    legacy: true,
  );
}
