package com.pickd.pickd

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val channelName = "com.pickd.pickd/player_controls"
    private val installer by lazy { ApkInstaller(this) }

    override fun onDestroy() {
        installer.close()
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Sentry labels crash reports with the ID it keeps in this file. One
        // value for every phone identifies none of them.
        runCatching { File(filesDir, "INSTALLATION").writeText("anonymous") }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                when (call.method) {
                    "getBrightness" -> {
                        val current = window.attributes.screenBrightness
                        if (current >= 0f) {
                            result.success(current.toDouble().coerceIn(0.0, 1.0))
                        } else {
                            val sys = Settings.System.getInt(
                                contentResolver,
                                Settings.System.SCREEN_BRIGHTNESS,
                                128,
                            )
                            result.success((sys / 255.0).coerceIn(0.0, 1.0))
                        }
                    }

                    "setBrightness" -> {
                        val value = call.argument<Double>("value") ?: 0.5
                        val lp = window.attributes
                        lp.screenBrightness = value.toFloat().coerceIn(0.01f, 1.0f)
                        window.attributes = lp
                        result.success(null)
                    }

                    "resetBrightness" -> {
                        val lp = window.attributes
                        lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        window.attributes = lp
                        result.success(null)
                    }

                    "getVolume" -> {
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val current = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                        result.success((current.toDouble() / max).coerceIn(0.0, 1.0))
                    }

                    "setVolume" -> {
                        val value = call.argument<Double>("value") ?: 0.5
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val target = (value.coerceIn(0.0, 1.0) * max).roundToInt()
                        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                        result.success(null)
                    }

                    "getAppVersion" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(info.versionName ?: "2.0.0")
                    }

                    "getCacheDir" -> {
                        result.success(cacheDir.absolutePath)
                    }

                    "sha256" -> {
                        val path = call.argument<String>("path")
                        installer.sha256(path.orEmpty(), result)
                    }

                    "canRequestPackageInstalls" -> {
                        val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                            packageManager.canRequestPackageInstalls()
                        result.success(allowed)
                    }

                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(permIntent)
                        }
                        result.success(null)
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.success("error")
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(permIntent)
                            result.success("permission_needed")
                            return@setMethodCallHandler
                        }
                        val file = File(path)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            installer.install(file, result)
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            file,
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_ACTIVITY_NEW_TASK,
                            )
                        }
                        startActivity(intent)
                        result.success("started")
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
