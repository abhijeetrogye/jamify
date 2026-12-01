import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/logging/app_log.dart';
import 'chat_service.dart';
import 'device_files.dart';
import 'local/app_database.dart';
import 'outbox.dart';

/// A photo ready to send: already compressed, with its size.
class PreparedPhoto {
  const PreparedPhoto({
    required this.path,
    required this.name,
    required this.size,
    required this.width,
    required this.height,
  });

  final String path;
  final String name;
  final int size;
  final int width;
  final int height;
}

/// A file ready to send.
class PreparedFile {
  const PreparedFile({
    required this.path,
    required this.name,
    required this.size,
    required this.mime,
  });

  final String path;
  final String name;
  final int size;
  final String mime;
}

class MediaTooLarge implements Exception {
  const MediaTooLarge();
}

class MediaTypeBlocked implements Exception {
  const MediaTypeBlocked();
}

/// Photos, files, and voice notes on this phone (features.md section 6): picking and
/// compressing, the download cache, and saving or opening files.
class MediaService {
  MediaService({
    required this.client,
    required this.chat,
    this.deviceFiles = const DeviceFiles(),
  });

  static const _tag = 'media';
  static const _uuid = Uuid();

  /// Limits from features.md section 7.
  static const maxFileBytes = 5 * 1024 * 1024;
  static const photoLongestSide = 1280;
  static const photoQuality = 70;
  static const maxPhotosPerSend = 5;

  /// Allowed document types. Executables and archives are blocked (features.md 6.3).
  static const fileMimeByExtension = <String, String>{
    'pdf': 'application/pdf',
    'txt': 'text/plain',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  };

  final SupabaseClient client;
  final ChatService chat;
  final DeviceFiles deviceFiles;

  final ImagePicker _picker = ImagePicker();
  final Map<String, Future<File?>> _inFlight = {};

  Future<Directory> _mediaDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'media'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  // ---------------------------------------------------------------------------
  // Picking and preparing
  // ---------------------------------------------------------------------------

  /// Gallery photos (up to five), compressed and stripped of location data.
  Future<List<PreparedPhoto>> pickPhotos() async {
    final picked = await _picker.pickMultiImage(limit: maxPhotosPerSend);
    final out = <PreparedPhoto>[];
    for (final file in picked.take(maxPhotosPerSend)) {
      final prepared = await preparePhoto(file.path);
      if (prepared != null) out.add(prepared);
    }
    return out;
  }

  /// Profile picture under the 1 MB `avatars` bucket limit. Returns null only if the user cancels.
  /// Throws if the gallery pick or compress step fails so the UI can show an error.
  Future<File?> pickAvatar() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (picked == null) return null;

    final dir = await _mediaDir();
    final target = p.join(dir.path, 'avatar_${_uuid.v4()}.jpg');
    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        picked.path,
        target,
        quality: 80,
        minWidth: 256,
        minHeight: 256,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (result != null) {
        final file = File(result.path);
        if (await file.length() > 0) return file;
      }
    } catch (error) {
      AppLog.warn(
        _tag,
        'avatar compress failed, using picker file',
        error: error,
      );
    }

    // Fallback: copy the (already quality-limited) picker file as JPEG bytes.
    final fallback = File(target);
    await fallback.writeAsBytes(await picked.readAsBytes(), flush: true);
    if (await fallback.length() == 0) {
      throw StateError('empty_avatar');
    }
    if (await fallback.length() > 1048576) {
      throw StateError('avatar_too_large');
    }
    return fallback;
  }

  /// One camera photo, compressed.
  Future<PreparedPhoto?> takePhoto() async {
    final shot = await _picker.pickImage(source: ImageSource.camera);
    if (shot == null) return null;
    return preparePhoto(shot.path);
  }

  /// Resizes to 1280 px on the longest side at about 70% JPEG quality. Re-encoding drops the
  /// metadata (location, device), as features.md 6.1 requires.
  Future<PreparedPhoto?> preparePhoto(String sourcePath) async {
    try {
      final source = await _dimensions(sourcePath);
      final dir = await _mediaDir();
      final id = _uuid.v4();
      final target = p.join(dir.path, 'out_$id.jpg');
      final longest = source.$1 > source.$2 ? source.$1 : source.$2;
      final scale = longest > photoLongestSide
          ? photoLongestSide / longest
          : 1.0;
      final minW = (source.$1 * scale).round().clamp(1, 1 << 14);
      final minH = (source.$2 * scale).round().clamp(1, 1 << 14);
      var result = await FlutterImageCompress.compressAndGetFile(
        sourcePath,
        target,
        quality: photoQuality,
        minWidth: minW,
        minHeight: minH,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      if (result == null) return null;
      var size = await result.length();
      var dims = await _dimensions(result.path);
      if (size > maxFileBytes) {
        // Extremely large originals: a second, smaller pass.
        result = await FlutterImageCompress.compressAndGetFile(
          result.path,
          p.join(dir.path, 'out2_$id.jpg'),
          quality: 55,
          minWidth: 960,
          minHeight: 960,
        );
        if (result == null) return null;
        size = await result.length();
        dims = await _dimensions(result.path);
      }
      return PreparedPhoto(
        path: result.path,
        name: 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg',
        size: size,
        width: dims.$1,
        height: dims.$2,
      );
    } catch (error) {
      AppLog.warn(_tag, 'photo preparation failed', error: error);
      return null;
    }
  }

  Future<(int, int)> _dimensions(String path) async {
    final bytes = await File(path).readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final dims = (descriptor.width, descriptor.height);
      descriptor.dispose();
      return dims;
    } finally {
      buffer.dispose();
    }
  }

  /// Picks one document. Throws [MediaTooLarge] or [MediaTypeBlocked] for rejected files.
  Future<PreparedFile?> pickDocument() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: fileMimeByExtension.keys.toList(),
    );
    final path = file?.path;
    if (file == null || path == null) return null;
    final ext = p.extension(file.name).replaceFirst('.', '').toLowerCase();
    final mime = fileMimeByExtension[ext];
    if (mime == null) throw const MediaTypeBlocked();
    final size = await File(path).length();
    if (size > maxFileBytes) throw const MediaTooLarge();
    // Keep our own copy: the picker's cache can be cleared.
    final dir = await _mediaDir();
    final kept = p.join(
      dir.path,
      'out_${_uuid.v4()}_${ChatService.safeFileName(file.name)}',
    );
    await File(path).copy(kept);
    return PreparedFile(path: kept, name: file.name, size: size, mime: mime);
  }

  // ---------------------------------------------------------------------------
  // Download cache
  // ---------------------------------------------------------------------------

  /// The file for a media message on this phone: our own copy, or downloaded now.
  /// Concurrent callers share one download. Null when the file is gone from the server.
  Future<File?> ensureLocal(LocalMessage message) {
    final existing = message.localPath;
    if (existing != null && File(existing).existsSync()) {
      return Future.value(File(existing));
    }
    final path = message.mediaPath;
    if (path == null) return Future.value(null);
    return _inFlight.putIfAbsent(message.id, () async {
      try {
        final bytes = await client.storage.from(mediaBucket).download(path);
        final dir = await _mediaDir();
        final folder = Directory(p.join(dir.path, message.id));
        await folder.create(recursive: true);
        final file = File(p.join(folder.path, message.mediaName ?? 'file'));
        await file.writeAsBytes(bytes, flush: true);
        await chat.setLocalPath(message.id, file.path);
        return file;
      } catch (error) {
        AppLog.warn(_tag, 'download failed', error: error);
        return null;
      } finally {
        unawaited(_inFlight.remove(message.id));
      }
    });
  }

  /// The file's bytes straight from the server, never stored on the phone (view-once photos).
  Future<Uint8List?> downloadBytes(LocalMessage message) async {
    final path = message.mediaPath;
    if (path == null) return null;
    try {
      return await client.storage.from(mediaBucket).download(path);
    } catch (error) {
      AppLog.warn(_tag, 'download failed', error: error);
      return null;
    }
  }

  /// Saves to the gallery (images) or Downloads (everything else). Returns where it went.
  Future<String?> saveToDevice(LocalMessage message) async {
    final file = await ensureLocal(message);
    if (file == null) return null;
    final name = message.mediaName ?? p.basename(file.path);
    final mime = message.mediaMime ?? 'application/octet-stream';
    return message.type == 'image'
        ? deviceFiles.saveToGallery(file.path, name, mime)
        : deviceFiles.saveToDownloads(file.path, name, mime);
  }

  /// Opens in another app. Returns false when no app can open the type or the file is gone.
  Future<bool> openExternally(LocalMessage message) async {
    final file = await ensureLocal(message);
    if (file == null) return false;
    return deviceFiles.open(
      file.path,
      message.mediaMime ?? 'application/octet-stream',
    );
  }
}
