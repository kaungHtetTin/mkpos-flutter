import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';

class FoundationScreen extends StatefulWidget {
  final AppConfig config;
  final Future<void> Function() checkConnection;
  final VoidCallback? onOpenComponents;
  const FoundationScreen({
    super.key,
    required this.config,
    required this.checkConnection,
    this.onOpenComponents,
  });
  @override
  State<FoundationScreen> createState() => _FoundationScreenState();
}

class _FoundationScreenState extends State<FoundationScreen> {
  bool _checking = false, _connected = false, _failed = false;
  String _status = 'Ready to check the live API connection.';
  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _failed = false;
      _connected = false;
      _status = 'Checking connection…';
    });
    try {
      await widget.checkConnection();
      if (mounted) {
        setState(() {
          _connected = true;
          _status = 'Connected. The live API is healthy.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _failed = true;
          _status = error is ApiException
              ? error.message
              : 'Unable to connect. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    return MkPageScaffold(
      title: mkAppName,
      showBrand: true,
      actions: [
        MkIconButton(
          label: 'Components',
          icon: MkIcons.palette,
          onPressed:
              widget.onOpenComponents ??
              () => Navigator.pushNamed(context, '/components'),
        ),
      ],
      body: MkPageBody(
        scrollKey: const PageStorageKey('foundation-scroll'),
        child: MkStack(
          gap: MkSpace.xl,
          children: [
            const MkPageHeading(
              eyebrow: 'PHASE 0 · FLUTTER FOUNDATION',
              title: 'Your business, on the move.',
              subtitle: 'The Android and iOS foundation starts here. We’ll build and test each business workflow one phase at a time.',
            ),
            MkResponsiveColumns(
              primary: MkPanel(
                title: 'Live API connection',
                child: MkStack(
                  children: [
                    const Text(
                      'Check that this device can reach the MKPOS server.',
                    ),
                    SelectableText(
                      widget.config.apiUrl.toString(),
                      style: text.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    MkNotice(
                      message: _status,
                      tone: _failed
                          ? MkTone.danger
                          : _connected
                          ? MkTone.success
                          : MkTone.info,
                    ),
                    MkButton(
                      label: 'Check connection',
                      busyLabel: 'Checking connection…',
                      icon: MkIcons.broadcast,
                      busy: _checking,
                      onPressed: _check,
                    ),
                    Text(
                      'This check only reads server health. Sign-in arrives in Phase 1.',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              secondary: MkStack(
                gap: MkSpace.xl,
                children: [
                  MkPanel(
                    title: 'Built for every screen',
                    child: MkStack(
                      children: [
                        const Text(
                          'Phone, tablet, and landscape layouts share the same workflows.',
                        ),
                        Text(
                          'Current layout: ${width >= AppLayout.wide
                              ? 'Wide'
                              : width >= AppLayout.tablet
                              ? 'Tablet'
                              : 'Phone'}',
                          key: const Key('layout-label'),
                        ),
                      ],
                    ),
                  ),
                  const MkPanel(
                    title: 'Next: account and navigation',
                    child: MkStack(
                      children: [
                        Text(
                          'Sign-in, session restore, permissions, and the same grouped menu as the current MKPOS mobile app. Sell remains the default workspace.',
                        ),
                        Text('Business screens will be added phase by phase.'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
