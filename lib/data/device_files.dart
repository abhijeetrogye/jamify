import 'package:flutter/services.dart';

import '../core/logging/app_log.dart';

/// Thin wrapper over the Android channel in MainActivity.kt: save to the gallery or the
/// Downloads folder, and open a file in another app.
class DeviceFiles {
  const DeviceFiles();

  static const _channel = MethodChannel('com.jamify.jamify/files');
  static const _tag = 'device_files';

  /// Copies an image into Pictures/Jamify. Returns the folder path shown to the user, or null.
  Future<String?> saveToGallery(String path, String name, String mime) =>
      _save('saveToGallery', path, name, mime);

  /// Copies any file into Downloads/Jamify. Returns the folder path shown to the user, or null.
  Future<String?> saveToDownloads(String path, String name, String mime) =>
      _save('saveToDownloads', path, name, mime);

  /// Opens the file in the phone's own viewer. False when no app can open this type.
  Future<bool> open(String path, String mime) async {
    try {
      return await _channel.invokeMethod<bool>('openFile', {
            'path': path,
            'name': '',
            'mime': mime,
          }) ??
          false;
    } on PlatformException catch (error) {
      AppLog.warn(_tag, 'open failed', error: error);
      return false;
    }
  }

  Future<String?> _save(
    String method,
    String path,
    String name,
    String mime,
  ) async {
    try {
      return await _channel.invokeMethod<String>(method, {
        'path': path,
        'name': name,
        'mime': mime,
      });
    } on PlatformException catch (error) {
      AppLog.warn(_tag, 'save failed', error: error);
      return null;
    }
  }
}
