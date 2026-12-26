import 'features/offline/native_store.dart';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/ui/haptics.dart';
import 'core/l10n/language_store.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/storage/token_store.dart';

void main() => startApp();

void startApp({TokenStore? tokens}) {
  WidgetsFlutterBinding.ensureInitialized();
  MkHaptics.restore();
  final config = AppConfig.fromEnvironment();
  runApp(
    MkposApp(
      config: config,
      languageStore: const DeviceLanguageStore(),
      offlineStore: createOfflineStore(),
      api: ApiClient(config: config, tokens: tokens ?? createTokenStore()),
    ),
  );
}
