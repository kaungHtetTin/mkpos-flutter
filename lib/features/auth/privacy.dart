import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../workspace/workspace_controller.dart';
import '../legal_link.dart';
import 'account_deletion.dart';
import 'safety_action.dart';

void openPrivacy(BuildContext context, WorkspaceController workspace) {
  openLegalPage(
    context,
    LegalPage.privacy,
    action: Builder(
      builder: (context) => IconButton(
        tooltip: 'Account deletion',
        icon: const MkIcon(MkIcons.manageAccount),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => MkPageScaffold(
              title: 'Account deletion',
              body: ListView(
                padding: MkSpace.pagePadding,
                children: [
                  MkButton(
                    label: 'Delete account',
                    variant: MkButtonVariant.danger,
                    onPressed: () => openAccountDeletion(context, workspace),
                  ),
                  SafetyAction.deleteAccount(workspace),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
