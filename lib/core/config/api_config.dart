import 'package:flutter/foundation.dart';

/// Blood-Connect backend (blood_connect_backend) location.
///
/// Debug/profile builds default to [localBackend], so a plain `flutter run`
/// works on a USB-connected phone after forwarding the port once per
/// connection:
///
///     adb reverse tcp:8000 tcp:8000
///     flutter run
///
/// (127.0.0.1 on the phone is then the PC's backend, over the cable; this
/// also works when the router keeps the phone and PC apart on Wi-Fi.)
/// Override it when needed, e.g. on the Android emulator or over Wi-Fi:
///
///     flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
///
/// Release builds have no default: pass the deployed HTTPS URL.
abstract final class ApiConfig {
  /// The PC's backend through `adb reverse` (debug and profile builds only).
  static const String localBackend = 'http://127.0.0.1:8000';

  static const String _fromBuild = String.fromEnvironment('API_BASE_URL');

  static const String baseUrl = _fromBuild != ''
      ? _fromBuild
      : (kReleaseMode ? '' : localBackend);

  static bool get isConfigured => baseUrl.trim().isNotEmpty;

  /// [path] must start with `/`.
  static Uri endpoint(String path, {String? base}) {
    final root = (base ?? baseUrl).trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$root$path');
  }
}
