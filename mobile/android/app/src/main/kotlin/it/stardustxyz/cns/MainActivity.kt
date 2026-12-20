package it.stardustxyz.cns

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // Android can display FCM messages without running Dart. Keep delivery blocked across
    // restarts while the old token is still awaiting revocation (e.g. offline logout).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val receiver = ComponentName(packageName, "com.google.firebase.iid.FirebaseInstanceIdReceiver")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cns/push").setMethodCallHandler { call, result ->
            when (call.method) {
                "blocked" -> result.success(packageManager.getComponentEnabledSetting(receiver) ==
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
                "block", "resume" -> {
                    val block = call.method == "block"
                    packageManager.setComponentEnabledSetting(receiver,
                        if (block) PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                        else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT,
                        PackageManager.DONT_KILL_APP)
                    if (block) getSystemService(NotificationManager::class.java)?.cancelAll()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createChannels()
    }

    /**
     * The two kinds of notification sent by GitHub (app/services/fcm.py): "uscite" with the
     * phone's sound, "notte" (23-8) without sound. Android 8+ needs them before they arrive;
     * the person can change each one in the phone's settings.
     */
    private fun createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(
            NotificationChannel("uscite", "Uscite nuove", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Le uscite nuove degli artisti in Controllare"
            },
        )
        manager.createNotificationChannel(
            NotificationChannel("notte", "Di notte, senza suono", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Le uscite trovate tra le 23 e le 8"
            },
        )
    }
}
