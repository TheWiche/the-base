import 'package:flutter/services.dart';

/// What only Android itself can do (see MainActivity.kt).
abstract final class DeviceChannel {
  static const _channel = MethodChannel('com.thebase.app/device');

  /// Opens Android's installer for a downloaded APK.
  static Future<void> installApk(String path) =>
      _channel.invokeMethod<void>('installApk', {'path': path});

  static Future<void> keepScreenOn(bool on) =>
      _channel.invokeMethod<void>('keepScreenOn', {'on': on});
}
