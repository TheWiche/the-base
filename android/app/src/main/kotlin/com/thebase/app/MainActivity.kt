package com.thebase.app

import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.View
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : FlutterActivity() {
    private val channelName = "com.thebase.app/gallery"
    private val deviceChannelName = "com.thebase.app/device"
    private val subDir = "TheBase_Transferencias"

    override fun onCreate(savedInstanceState: Bundle?) {
        // Reopened from the recent apps: the invitation that started it was already used.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) intent.data = null
        super.onCreate(savedInstanceState)

        // Force the Android Window to a fully transparent navigation bar at the
        // native level. Flutter's SystemChrome calls happen later and can be
        // overridden by MIUI's gesture-area scrim; setting it here, before
        // Flutter initialises, is the ground-truth override.
        window.navigationBarColor = android.graphics.Color.TRANSPARENT

        // Disable Android 10+ automatic gray contrast scrim on the gesture area.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }

        // Extend Flutter's layout behind the navigation bar (edge-to-edge).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToGallery" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val fileName = call.argument<String>("fileName")
                        if (sourcePath == null || fileName == null) {
                            result.error("ARG", "sourcePath/fileName required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(saveImageToGallery(sourcePath, fileName))
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "installApk" -> {
                            installApk(File(call.argument<String>("path")!!))
                            result.success(null)
                        }
                        "keepScreenOn" -> {
                            val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                            if (call.argument<Boolean>("on") == true) {
                                window.addFlags(flag)
                            } else {
                                window.clearFlags(flag)
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("DEVICE", e.message, null)
                }
            }
    }

    /// Opens Android's installer. If this app may not install packages yet, Android itself
    /// offers the setting and goes on when the user comes back.
    private fun installApk(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
    }

    /// Copies [sourcePath] into the public Pictures/TheBase_Transferencias folder
    /// so the photo is visible in the device gallery. Uses MediaStore on
    /// Android 10+ (no permission required) and the legacy public dir + media
    /// scan on older versions.
    private fun saveImageToGallery(sourcePath: String, fileName: String): String {
        val source = File(sourcePath)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_PICTURES + "/" + subDir
                )
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values
            ) ?: throw IllegalStateException("MediaStore insert returned null")

            resolver.openOutputStream(uri).use { out ->
                FileInputStream(source).use { input -> input.copyTo(out!!) }
            }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri.toString()
        }

        // Android 9 and below — legacy public storage + media scan.
        val picturesDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            subDir
        )
        if (!picturesDir.exists()) picturesDir.mkdirs()
        val dest = File(picturesDir, fileName)
        FileInputStream(source).use { input ->
            dest.outputStream().use { out -> input.copyTo(out) }
        }
        MediaScannerConnection.scanFile(
            applicationContext, arrayOf(dest.absolutePath), arrayOf("image/jpeg"), null
        )
        return dest.absolutePath
    }
}
