package com.pickd.pickd

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/**
 * Installs an update through a PackageInstaller session (Android 12+), which
 * Android may accept without asking. It still asks the first time.
 */
class ApkInstaller(private val activity: Activity) {
    private val action = "${activity.packageName}.INSTALL_STATUS"

    // The install Dart is waiting on. Both are only touched on the main thread.
    private var pending: MethodChannel.Result? = null
    private var sessionId = -1
    private var listening = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
            if (id != sessionId) return
            when (
                intent.getIntExtra(
                    PackageInstaller.EXTRA_STATUS,
                    PackageInstaller.STATUS_FAILURE,
                )
            ) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    @Suppress("DEPRECATION")
                    val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    val opened = confirm != null && runCatching {
                        activity.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }.isSuccess
                    if (!opened) finish("failed")
                }

                PackageInstaller.STATUS_SUCCESS -> finish("installed")
                PackageInstaller.STATUS_FAILURE_ABORTED -> finish("cancelled")
                else -> finish("failed")
            }
        }
    }

    fun sha256(path: String, result: MethodChannel.Result) {
        thread {
            val hex = runCatching {
                val digest = MessageDigest.getInstance("SHA-256")
                File(path).inputStream().use { input ->
                    val buffer = ByteArray(1 shl 16)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        digest.update(buffer, 0, read)
                    }
                }
                digest.digest().joinToString("") { "%02x".format(it) }
            }.getOrNull()
            activity.runOnUiThread { result.success(hex) }
        }
    }

    @RequiresApi(Build.VERSION_CODES.S)
    fun install(file: File, result: MethodChannel.Result) {
        // A confirm screen left unanswered never reports back, so start over.
        finish("cancelled")
        pending = result
        if (!listening) {
            ContextCompat.registerReceiver(
                activity,
                receiver,
                IntentFilter(action),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            listening = true
        }
        val installer = activity.packageManager.packageInstaller
        thread {
            var id = -1
            try {
                installer.mySessions.forEach {
                    runCatching { installer.abandonSession(it.sessionId) }
                }
                val params = PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL,
                )
                params.setAppPackageName(activity.packageName)
                params.setRequireUserAction(
                    PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED,
                )
                id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    session.openWrite("pickd.apk", 0, file.length()).use { out ->
                        file.inputStream().use { it.copyTo(out) }
                        session.fsync(out)
                    }
                    activity.runOnUiThread { if (pending === result) sessionId = id }
                    val status = PendingIntent.getBroadcast(
                        activity,
                        id,
                        Intent(action).setPackage(activity.packageName),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                    )
                    session.commit(status.intentSender)
                }
            } catch (_: Exception) {
                if (id >= 0) runCatching { installer.abandonSession(id) }
                activity.runOnUiThread { if (pending === result) finish("failed") }
            }
        }
    }

    fun close() {
        if (listening) activity.unregisterReceiver(receiver)
        listening = false
        pending = null
    }

    private fun finish(status: String) {
        pending?.success(status)
        pending = null
        sessionId = -1
    }
}
