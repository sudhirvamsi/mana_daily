package com.maviq.app

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

// Health Connect's permission request and the fingerprint prompt need a ComponentActivity.
class MainActivity : FlutterFragmentActivity() {
    private var alarms: MethodChannel? = null

    /** The page of a stopped reminder, until the Flutter side has asked for it. */
    private var tool: String? = null

    // Blocks screenshots and screen recording of the whole app, and hides it in
    // Recents. Set first, so that nothing is ever drawn without it.
    override fun onCreate(savedInstanceState: Bundle?) {
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        // Not again when Android rebuilds the screen or reopens it from Recents.
        if (savedInstanceState == null && (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) stopAlarm(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (stopAlarm(intent)) alarms?.invokeMethod("open", null)
    }

    /** Stop on a ringing reminder opens the app this way. */
    private fun stopAlarm(intent: Intent): Boolean {
        tool = intent.getStringExtra(Alarms.EXTRA_TOOL) ?: return false
        AlarmService.stop(this)
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        connectBankInbox(flutterEngine)
        GlassBackdrop.register(this, flutterEngine)
        alarms = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maviq/alarms").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "sync" -> result.success(Alarms.sync(applicationContext).let { null })
                    "ring" -> result.success(Alarms.ring(applicationContext, listOf(Reminder.of(JSONObject(call.arguments as String)))).let { null })
                    "ringing" -> result.success(AlarmService.ringing())
                    "answered" -> result.success(AlarmService.answered((call.arguments as List<*>).filterIsInstance<Int>()).let { null })
                    "hasAutostart" -> result.success(Autostart.exists())
                    "openAutostart" -> result.success(Autostart.open(this@MainActivity).let { null })
                    "takeTool" -> {
                        result.success(tool)
                        tool = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BankInbox.onArrival = null
        alarms = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun connectBankInbox(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maviq/bank_inbox")
        BankInbox.onArrival = { runOnUiThread { channel.invokeMethod("arrived", null) } }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    BankInbox.reconnect(this)
                    BankNotificationListener.catchUp()
                    result.success(BankInbox.status(this))
                }
                "configure" -> {
                    BankInbox.configure(this, call.argument<Boolean>("on") == true, call.argument<Boolean>("apps") == true, call.argument<Boolean>("email") == true, call.argument<List<String>>("offApps").orEmpty().toSet())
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
