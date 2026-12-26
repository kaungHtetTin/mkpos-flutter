import '../shop/shop_section.dart';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import 'workspace_controller.dart';
import 'workspace_modules.dart';
import 'navigation_copy.dart';

/// No fabricated business records or module mutations in this delivery.
class ModulePlaceholder extends StatefulWidget {
  final WorkspaceController workspace;
  final WorkspaceModule module;
  final ShopSection? shopSection;
  const ModulePlaceholder({
    super.key,
    required this.workspace,
    required this.module,
    this.shopSection,
  });
  @override
  State<ModulePlaceholder> createState() => _ModulePlaceholderState();
}

class _ModulePlaceholderState extends State<ModulePlaceholder> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.workspace, widget.workspace.auth]),
    builder: (context, _) {
      final workspace = widget.workspace,
          auth = workspace.auth,
          t = NavigationCopy(auth.myanmar),
          module = widget.module;
      final label =
          widget.shopSection?.title(auth.myanmar) ??
          t.module(module.id, module.label);
      final session = auth.session;
      final subscription = session?.data['subscription'];
      final blocked =
          subscription is Map &&
          subscription['is_valid'] == false &&
          widget.shopSection == null &&
          !['billing', 'settings', 'chat'].contains(module.id);
      return LayoutBuilder(
        builder: (context, box) => MkPageBody(
          scrollKey: PageStorageKey(
            'placeholder-${widget.shopSection?.path ?? module.id}',
          ),
          refreshApp: workspace.refresh,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (box.maxHeight - 48).clamp(0, double.infinity),
            ),
            child: MkStack(
              children: [
                if (workspace.error != null)
                  MkNotice(message: workspace.error!, tone: MkTone.warning),
                if (auth.error != null)
                  MkNotice(message: auth.error!, tone: MkTone.danger),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: MkSpace.md),
                  child: MkPanel(
                    child: MkStack(
                      children: [
                        Center(
                          child: MkReferenceIcon(
                            blocked ? 'credit-card' : 'construction',
                            size: 28,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                        ),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          auth.myanmar
                              ? 'ဤစာမျက်နှာသည် လမ်းညွှန်မီနူးနှင့် ချိတ်ဆက်ထားသော နမူနာစာမျက်နှာဖြစ်သည်။'
                              : '$label is connected to the navigation system. This is a placeholder page.',
                          textAlign: TextAlign.center,
                        ),
                        if (blocked) ...[
                          const MkNotice(
                            message: 'Your subscription does not currently provide access to this workspace. Open Billing to review your plan.',
                            tone: MkTone.warning,
                          ),
                          MkButton(
                            label: 'Open Billing',
                            onPressed: () => context.go('/billing'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
