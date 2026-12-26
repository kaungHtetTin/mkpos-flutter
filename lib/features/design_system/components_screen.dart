import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';

/// Local examples only. This route never calls an API or changes business data.
class ComponentsScreen extends StatefulWidget {
  final Brightness initialBrightness;
  const ComponentsScreen({
    super.key,
    this.initialBrightness = Brightness.light,
  });
  @override
  State<ComponentsScreen> createState() => _ComponentsScreenState();
}

class _ComponentsScreenState extends State<ComponentsScreen> {
  final _search = TextEditingController();
  late bool _dark = widget.initialBrightness == Brightness.dark;
  bool _compact = true, _active = true, _checked = false;
  bool _selected = false;
  String? _category = 'all';
  String? _notice;
  MkListStatus _listStatus = MkListStatus.more;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.build(
      brightness: _dark ? Brightness.dark : Brightness.light,
      density: _compact ? MkDensity.compact : MkDensity.comfortable,
    ),
    child: Builder(
      builder: (context) => MkPageScaffold(
        title: 'Components',
        body: MkPageBody(
          scrollKey: const PageStorageKey('components-scroll'),
          child: MkStack(
            gap: MkSpace.xl,
            children: [
              const MkPageHeading(
                title: 'Shared UI library',
                subtitle: 'Local examples of the components used across MKPOS. These controls do not change business data.',
              ),
              MkPanel(
                title: 'Appearance',
                child: MkStack(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Dark preview'),
                      value: _dark,
                      onChanged: (value) => setState(() => _dark = value),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Compact spacing'),
                      subtitle: const Text(
                        'Touch targets stay at least 48 pixels.',
                      ),
                      value: _compact,
                      onChanged: (value) => setState(() => _compact = value),
                    ),
                    Text(
                      'Typography / စာလုံးပုံစံ',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Text('ပစ္စည်းစာရင်း • အရောင်း • ဝယ်ယူမှု'),
                    const Text(
                      'One font family, shared text sizes and line heights.',
                    ),
                  ],
                ),
              ),
              MkPanel(
                title: 'Buttons and feedback',
                child: MkStack(
                  children: [
                    if (_notice != null)
                      MkNotice(
                        message: _notice!,
                        tone: MkTone.success,
                        onDismiss: () => setState(() => _notice = null),
                      ),
                    Wrap(
                      spacing: MkSpace.sm,
                      runSpacing: MkSpace.sm,
                      children: [
                        MkButton(
                          label: 'Primary action',
                          icon: MkIcons.add,
                          onPressed: () => setState(
                            () =>
                                _notice = 'Primary action selected in preview.',
                          ),
                        ),
                        MkButton(
                          label: 'Secondary',
                          variant: MkButtonVariant.secondary,
                          onPressed: () => setState(
                            () => _notice =
                                'Secondary action selected in preview.',
                          ),
                        ),
                        MkButton(
                          label: 'Text action',
                          variant: MkButtonVariant.ghost,
                          onPressed: () => setState(
                            () => _notice = 'Text action selected in preview.',
                          ),
                        ),
                        const MkButton(label: 'Disabled', onPressed: null),
                        const MkButton(
                          label: 'Saving…',
                          busy: true,
                          onPressed: null,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: MkSpace.sm,
                      runSpacing: MkSpace.sm,
                      children: [
                        for (final tone in MkTone.values)
                          MkBadge(tone.name, tone: tone),
                      ],
                    ),
                    const MkNotice(
                      message: 'The operation completed successfully.',
                      tone: MkTone.success,
                    ),
                    const MkNotice(
                      message: 'Review low-stock items before checkout.',
                      tone: MkTone.warning,
                    ),
                    const MkNotice(
                      message: 'A request failed. Keep entered values and allow retry.',
                      tone: MkTone.danger,
                    ),
                  ],
                ),
              ),
              MkAdaptiveGrid(
                children: const [
                  MkMetricCard(
                    label: 'Sales today',
                    value: '250,000 Ks',
                    hint: 'Preview data',
                    icon: MkIcon(MkIcons.sales),
                    amount: true,
                  ),
                  MkMetricCard(
                    label: 'Products',
                    value: '128',
                    hint: 'Preview data',
                    icon: MkIcon(MkIcons.product),
                    tone: MkTone.primary,
                  ),
                ],
              ),
              MkPanel(
                title: 'Fields and filters',
                child: MkStack(
                  children: [
                    MkFilterBar(
                      search: MkSearchField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                      ),
                      actions: [
                        MkButton(
                          label: 'Filters',
                          icon: MkIcons.funnelSimple,
                          variant: MkButtonVariant.secondary,
                          onPressed: () => showMkSheet<void>(
                            context,
                            title: 'Filter choices',
                            child: const Text(
                              'Filters use shared fields and actions. This sample has no server query.',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_search.text.isNotEmpty)
                      Text('Search preview: ${_search.text}'),
                    const MkTextField(
                      label: 'Product name',
                      required: true,
                      hint: 'Enter a name',
                      help: 'Shared label, border and focus styling.',
                    ),
                    const MkTextField(
                      label: 'Validation example',
                      error: 'A barcode must be unique.',
                    ),
                    const MkTextField(
                      label: 'Notes',
                      maxLines: 3,
                      hint: 'Optional notes',
                    ),
                    MkSelect<String>(
                      label: 'Category',
                      value: _category,
                      options: const {
                        'all': 'All categories',
                        'retail': 'Retail',
                      },
                      onChanged: (value) => setState(() => _category = value),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include inactive records'),
                      value: _checked,
                      onChanged: (value) =>
                          setState(() => _checked = value ?? false),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active'),
                      value: _active,
                      onChanged: (value) => setState(() => _active = value),
                    ),
                    Wrap(
                      spacing: MkSpace.sm,
                      children: [
                        FilterChip(
                          label: const Text('In stock'),
                          selected: _selected,
                          onSelected: (value) =>
                              setState(() => _selected = value),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              MkPanel(
                title: 'Records and details',
                child: MkStack(
                  children: [
                    MkRecordTile(
                      title: 'Sample customer',
                      subtitle: 'Contact and balance summary',
                      leading: const MkAvatar(name: 'Sample customer'),
                      trailing: const MkBadge('Active', tone: MkTone.success),
                      onTap: () => showMkSheet<void>(
                        context,
                        title: 'Sample detail',
                        child: const MkKeyValue('Balance', '12,500 Ks'),
                      ),
                    ),
                    const MkKeyValue('Reference', 'INV-2026-0001'),
                    const MkKeyValue('Total', '250,000 Ks'),
                  ],
                ),
              ),
              MkPanel(
                title: 'Lists and empty states',
                child: MkStack(
                  children: [
                    const MkEmptyState(
                      title: 'No matching results',
                      message: 'Adjust the search or filters to try again.',
                    ),
                    const MkLoadingState(),
                    MkListFooter(
                      status: _listStatus,
                      onLoadMore: () =>
                          setState(() => _listStatus = MkListStatus.exhausted),
                    ),
                  ],
                ),
              ),
              MkPanel(
                title: 'Confirmations',
                child: MkButton(
                  label: 'Remove sample',
                  variant: MkButtonVariant.danger,
                  onPressed: () async {
                    final confirmed = await showMkConfirmation(
                      context,
                      title: 'Remove sample?',
                      message: 'This confirms a local preview action only.',
                      confirmLabel: 'Remove',
                      danger: true,
                    );
                    if (context.mounted) {
                      showMkSnackBar(
                        context,
                        confirmed
                            ? 'Sample removal confirmed in preview.'
                            : 'Sample removal cancelled.',
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
