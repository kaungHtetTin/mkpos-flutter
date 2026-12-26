part of 'settings.dart';

class _Appearance extends StatelessWidget {
  const _Appearance(this.workspace);
  final WorkspaceController workspace;

  @override
  Widget build(BuildContext context) {
    final prefs = workspace.preferences;
    final copy = NavigationCopy(workspace.auth.myanmar);
    String label(WorkspaceModule m) => copy.module(m.id, m.label);
    Future<void> save(Future<bool> result) async {
      if (!await result && context.mounted) {
        showMkSnackBar(
          context,
          'Preferences could not be saved.',
          tone: MkTone.warning,
        );
      }
    }

    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final available = workspace.modules;
        final tabs = prefs.visibleTabs(available);
        final canOverview = workspace.allowed('/reports/overview');
        final overview = canOverview && prefs.landing == 'overview';
        final start = available.where((m) => m.id == prefs.landing).firstOrNull;
        return MkPageBody(
          refreshApp: workspace.refresh,
          maxWidth: AppLayout.splitView,
          child: MkStack(
            children: [
              MkPanel(
                title: 'Theme',
                child: Wrap(
                  spacing: MkSpace.xs,
                  children: [
                    for (final mode in ThemeMode.values)
                      MkChoiceButton(
                        key: ValueKey('appearance-${mode.name}'),
                        label: switch (mode) {
                          ThemeMode.dark => 'Dark',
                          ThemeMode.light => 'Light',
                          ThemeMode.system => 'System default',
                        },
                        selected: prefs.theme.value == mode,
                        onPressed: () => save(prefs.update(mode: mode)),
                      ),
                  ],
                ),
              ),
              MkPanel(
                title: 'Animations',
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('Interface animations')),
                  value: prefs.animations,
                  onChanged: (v) => save(prefs.update(animate: v)),
                ),
              ),
              MkPanel(
                title: 'Landing page',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    overview
                        ? context.tr('Business overview')
                        : start == null
                        ? context.tr('Automatic')
                        : label(start),
                  ),
                  trailing: const MkIcon(MkIcons.expand),
                  onTap: () async {
                    final choice = await showMkSheet<String>(
                      context,
                      title: 'Landing page',
                      layout: MkSheetLayout.menu,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MkSheetAction(
                            value: '',
                            icon: MkIcons.house,
                            label: 'Automatic',
                            selected: start == null && !overview,
                          ),
                          if (canOverview)
                            MkSheetAction(
                              value: 'overview',
                              icon: MkIcons.squaresFour,
                              label: 'Business overview',
                              selected: overview,
                            ),
                          for (final m in available)
                            MkSheetAction(
                              value: m.id,
                              icon:
                                  MkIcons.named[m.icon] ?? MkIcons.squaresFour,
                              label: label(m),
                              literal: true,
                              selected: start == m,
                            ),
                        ],
                      ),
                    );
                    if (choice != null && context.mounted) {
                      await save(prefs.update(start: choice));
                    }
                  },
                ),
              ),
              if (available.any((m) => m.id == 'sell'))
                MkPanel(
                  title: 'Sell catalog',
                  child: Wrap(
                    spacing: MkSpace.sm,
                    children: [
                      for (final grid in [false, true])
                        MkChoiceButton(
                          label: grid ? 'Grid view' : 'List view',
                          selected: prefs.grid == grid,
                          onPressed: () => save(prefs.update(useGrid: grid)),
                        ),
                    ],
                  ),
                ),
              MkPanel(
                title: 'Bottom navigation',
                subtitle: 'Choose up to five shortcuts in the order you want.',
                child: Column(
                  children: [
                    for (final id in {...tabs, ...available.map((m) => m.id)})
                      CheckboxListTile(
                        key: ValueKey('pin-$id'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(label(WorkspaceModules.byId(id))),
                        secondary: tabs.contains(id)
                            ? MkBadge(
                                '${tabs.indexOf(id) + 1}',
                                tone: MkTone.primary,
                              )
                            : null,
                        value: tabs.contains(id),
                        onChanged:
                            (tabs.contains(id)
                                ? tabs.length <= 1
                                : tabs.length >= 5)
                            ? null
                            : (checked) {
                                final next = [...tabs];
                                if (checked == true) {
                                  next.add(id);
                                } else {
                                  next.remove(id);
                                }
                                save(prefs.update(tabs: next));
                              },
                      ),
                  ],
                ),
              ),
              MkButton(
                label: 'Reset personalization',
                variant: MkButtonVariant.secondary,
                onPressed: () => save(prefs.update(reset: true)),
              ),
            ],
          ),
        );
      },
    );
  }
}
