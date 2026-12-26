import 'package:material_ui/material_ui.dart';

import '../../core/work_store.dart';
import 'workspace_modules.dart';

/// Device preferences survive logout, but never cross business or user scopes.
class WorkspacePreferences extends ChangeNotifier {
  final theme = ValueNotifier(ThemeMode.system);
  String? _key;
  int _version = 0;
  String? landing;
  bool sidebarCollapsed = false;
  bool grid = false;
  bool animations = true;
  List<String>? _tabs;

  List<String> visibleTabs(List<WorkspaceModule> modules) {
    final allowed = modules.map((m) => m.id).toSet();
    final visible = (_tabs ?? WorkspaceModules.bottom)
        .where(allowed.contains)
        .toList();
    if (visible.isNotEmpty || _tabs == null) return visible;
    return WorkspaceModules.bottom.where(allowed.contains).toList();
  }

  Future<void> bind(String scope) async {
    final revision = ++_version;
    landing = null;
    sidebarCollapsed = false;
    grid = false;
    animations = true;
    _tabs = null;
    theme.value = ThemeMode.system;
    notifyListeners();
    _key = scope.isEmpty ? null : WorkStore.key(scope, 'appearance');
    if (_key == null) return;
    try {
      final data = await WorkStore.read(_key!)
          .timeout(const Duration(milliseconds: 900));
      if (revision != _version || data is! Map) return;
      final valid = WorkspaceModules.all.map((m) => m.id).toSet();
      if (data['landing'] == 'overview' || valid.contains(data['landing'])) {
        landing = data['landing'] as String;
      }
      sidebarCollapsed = data['sidebarCollapsed'] == true;
      grid = data['grid'] == true;
      animations = data['animations'] != false;
      if (data['tabs'] is List) {
        final ids = (data['tabs'] as List)
            .whereType<String>()
            .where(valid.contains)
            .toSet()
            .take(5)
            .toList();
        if (ids.isNotEmpty) _tabs = ids;
      }
      theme.value =
          ThemeMode.values.where((t) => t.name == data['theme']).firstOrNull ??
          ThemeMode.system;
      notifyListeners();
    } catch (_) {
      // A corrupt or unavailable local preference must not prevent sign-in.
    }
  }

  Future<bool> update({
    ThemeMode? mode,
    String? start,
    bool? collapseSidebar,
    bool? useGrid,
    bool? animate,
    List<String>? tabs,
    bool reset = false,
  }) async {
    final key = _key;
    if (key == null) return false;
    ++_version;
    if (reset) {
      landing = null;
      _tabs = null;
      sidebarCollapsed = false;
      grid = false;
      animations = true;
      theme.value = ThemeMode.system;
    } else {
      if (mode != null) theme.value = mode;
      if (start != null) landing = start.isEmpty ? null : start;
      if (animate != null) animations = animate;
      if (collapseSidebar != null) sidebarCollapsed = collapseSidebar;
      if (useGrid != null) grid = useGrid;
      if (tabs != null && tabs.isNotEmpty && tabs.length <= 5) {
        _tabs = List.unmodifiable(tabs);
      }
    }
    notifyListeners();
    try {
      await WorkStore.write(
        key,
        reset
            ? null
            : {
                'landing': landing,
                'tabs': _tabs,
                'sidebarCollapsed': sidebarCollapsed,
                'grid': grid,
                'animations': animations,
                'theme': theme.value.name,
              },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    ++_version;
    theme.dispose();
    super.dispose();
  }
}
