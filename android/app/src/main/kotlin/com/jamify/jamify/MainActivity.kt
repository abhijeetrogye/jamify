package com.jamify.jamify

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Opens this app's notification settings so a user who denied the prompt can turn
        // notifications back on (ux.md 2.7). Dart side: PushService.openSystemNotificationSettings.
        MethodChannel(messenger, "com.jamify.jamify/notifications")
            .setMethodCallHandler { call, result ->
                if (call.method == "openAppNotificationSettings") {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.fromParts("package", packageName, null))
                    }
                    startActivity(intent)
                    result.success(null)
                } else if (call.method == "openAppSettings") {
                    // Where a denied runtime permission (microphone, camera) is turned back on.
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(Uri.fromParts("package", packageName, null))
                    )
                    result.success(null)
                } else if (call.method == "openBatterySettings") {
                    // Optional tip for late pushes (ux.md 2.7). Opens the battery list rather than
                    // asking for the restricted exemption permission.
                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    result.success(null)
                } else if (call.method == "setKeepScreenOn") {
                    val on = call.arguments as? Boolean ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Saving media to the phone and opening it in another app (features.md section 6).
        // Dart side: DeviceFiles in lib/data/device_files.dart.
        MethodChannel(messenger, "com.jamify.jamify/files")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                val name = call.argument<String>("name") ?: "file"
                val mime = call.argument<String>("mime") ?: "application/octet-stream"
                if (path == null) {
                    result.error("bad_args", "path is required", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "saveToGallery" -> runAsync(result) {
                        saveCopy(File(path), name, mime, gallery = true)
                    }
                    "saveToDownloads" -> runAsync(result) {
                        saveCopy(File(path), name, mime, gallery = false)
                    }
                    "openFile" -> {
                        try {
                            val uri = FileProvider.getUriForFile(
                                this, "$packageName.fileprovider", File(path)
                            )
                            val intent = Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, mime)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.success(false)
                        } catch (e: Exception) {
                            result.error("open_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun runAsync(result: MethodChannel.Result, work: () -> String) {
        Thread {
            try {
                val saved = work()
                runOnUiThread { result.success(saved) }
            } catch (e: Exception) {
                runOnUiThread { result.error("save_failed", e.message, null) }
            }
        }.start()
    }

    /**
     * Copies [source] into Pictures/Jamify (gallery) or Downloads/Jamify. Android 10 and up use
     * MediaStore, which needs no storage permission; older versions write the public folder.
     */
    private fun saveCopy(source: File, name: String, mime: String, gallery: Boolean): String {
        val folder = if (gallery) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val collection = if (gallery) {
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "$folder/Jamify")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(collection, values)
                ?: throw IllegalStateException("Could not create the file")
            contentResolver.openOutputStream(uri)?.use { out ->
                FileInputStream(source).use { it.copyTo(out) }
            } ?: throw IllegalStateException("Could not write the file")
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "$folder/Jamify/$name"
        }
        val dir = File(Environment.getExternalStoragePublicDirectory(folder), "Jamify")
        if (!dir.exists()) dir.mkdirs()
        val target = File(dir, name)
        source.copyTo(target, overwrite = true)
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), arrayOf(mime), null)
        return "$folder/Jamify/$name"
    }
}
