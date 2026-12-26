package com.manadaily.app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Health Connect's permission request and the fingerprint prompt need a ComponentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        connectBankInbox(flutterEngine)
        // Hides the app in Recents and blocks screenshots while the app lock is on.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mana_daily/window").setMethodCallHandler { call, result ->
            if (call.method == "secure") {
                val flag = WindowManager.LayoutParams.FLAG_SECURE
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BankInbox.onArrival = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun connectBankInbox(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mana_daily/bank_inbox")
        BankInbox.onArrival = { runOnUiThread { channel.invokeMethod("arrived", null) } }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    BankInbox.reconnect(this)
                    BankNotificationListener.catchUp()
                    result.success(BankInbox.status(this))
                }
                "configure" -> {
                    BankInbox.configure(this, call.argument<Boolean>("on") == true, call.argument<Boolean>("apps") == true, call.argument<Boolean>("email") == true)
                    result.success(null)
                }
                "openAccessSettings" -> {
                    BankInbox.openAccessSettings(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Android opens the app this way to show why it reads health data.
    override fun getInitialRoute(): String? = when (intent?.action) {
        "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE",
        "android.intent.action.VIEW_PERMISSION_USAGE" -> "/privacy"
        else -> super.getInitialRoute()
    }
}
