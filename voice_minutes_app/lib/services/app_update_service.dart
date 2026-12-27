import 'package:app_updater/app_updater.dart';
import 'package:flutter/material.dart';

const kUpdateAppId = 'voice_minutes_app';
const kUpdateManifestUrl =
    'https://raw.githubusercontent.com/dungdt95/ai_project_releases/main/manifest.json';

const kAppUpdateConfig = UpdateConfig(
  appId: kUpdateAppId,
  manifestUrl: kUpdateManifestUrl,
);

/// Wrapper gọi plugin `app_updater` cho AI Voice Minutes.
class AppUpdateService {
  const AppUpdateService._();

  static Future<UpdateCheckResult> checkAndPrompt(
    BuildContext context, {
    bool manual = false,
    UpdateCoordinator? coordinator,
  }) {
    return AppUpdater.checkAndPrompt(
      context,
      config: kAppUpdateConfig,
      manual: manual,
      coordinator: coordinator,
    );
  }
}
