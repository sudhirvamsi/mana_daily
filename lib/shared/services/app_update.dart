import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

/// Offers a newer version from the Play Store when the app is opened. Google Play
/// shows the page with the Update button, then downloads, installs and reopens the
/// app by itself. Works only for an app that was installed from the Play Store.
Future<void> offerUpdate() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    if (shouldUpdate(await InAppUpdate.checkForUpdate())) await InAppUpdate.performImmediateUpdate();
  } catch (e) {
    // Offline, or not from the Play Store. Asked again when the app is next opened.
    debugPrint('No update check: $e');
  }
}

/// An update that was interrupted goes on as well.
bool shouldUpdate(AppUpdateInfo info) =>
    info.updateAvailability == UpdateAvailability.developerTriggeredUpdateInProgress || (info.updateAvailability == UpdateAvailability.updateAvailable && info.immediateUpdateAllowed);
