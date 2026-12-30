package com.maviq.app

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

/**
 * Keeps financial messages, one file each, in the app's private storage until the
 * Flutter side has read them. Everything else is dropped here and never stored.
 */
object BankInbox {
    @Volatile var onArrival: (() -> Unit)? = null

    private const val MAX_WAITING = 5000
    private const val MAX_LENGTH = 2000

    private val emailApps = setOf("com.google.android.gm", "com.microsoft.office.outlook", "com.yahoo.mobile.client.android.mail", "com.samsung.android.email.provider")
    // The same list as paymentApps in payment_sources.dart.
    private val moneyApps = setOf(
        "com.phonepe.app", "com.phonepe.app.business", "com.google.android.apps.nbu.paisa.user", "com.google.android.apps.nbu.paisa.merchant",
        "net.one97.paytm", "com.paytm.business", "in.org.npci.upiapp", "in.amazon.mShop.android.shopping", "com.dreamplug.androidapp",
        "com.mobikwik_new", "com.freecharge.android", "com.naviapp", "money.super.payments",
        "com.sbi.lotusintouch", "com.sbi.SBIFreedomPlus", "com.snapwork.hdfc", "com.csam.icici.bank.imobile",
        "com.axis.mobile", "com.msf.kbank.mobile",
    )

    // Some phones post SMS notifications from a package other than the default SMS app.
    private val smsApps = setOf(
        "com.google.android.apps.messaging", "com.samsung.android.messaging", "com.android.mms", "com.android.mms.service",
        "com.android.messaging", "com.oneplus.mms", "com.truecaller",
    )

    private val money = Regex("""(\brs\.?|\binr\.?|₹)\s*:?\s*-?\d|\b(debited|credited)\s+(by|with|for)\s+\d|\bbal(ance)?\b\W{0,8}\d""", RegexOption.IGNORE_CASE)
    private val event = Regex("""\b(credited|debited|deposited|withdrawn|spent|sent|paid|received|deducted|transferred|added|refunded|purchase|bal|balance|avlbal|emi|instal+ments?|debit|credit|money transfer|refund|reversed|reversal|failed|declined|unsuccessful|successful|completed)\b|\d\s*dr\b""", RegexOption.IGNORE_CASE)
    // The same rule as isOtp in message_parser.dart, so that a code never touches storage.
    private val otp = Regex(
        """\botp\b\W{0,3}(?:(?:is|no|code)\W{1,3})?\d{4,8}\b|\b(?:otp|code|password|pin)\b.{0,80}\bis\W{0,3}\d{4,8}\b|\b\d{4,8}\b\s+(?:is|as)\b.{0,40}\b(?:otp|password|code|pin)\b""",
        RegexOption.IGNORE_CASE,
    )

    fun isFinancial(text: String) = money.containsMatchIn(text) && event.containsMatchIn(text) && !otp.containsMatchIn(text)

    private fun prefs(c: Context) = c.getSharedPreferences("bank_inbox", Context.MODE_PRIVATE)
    fun isOn(c: Context) = prefs(c).getBoolean("on", false)

    /** Messages from before the user switched this on are none of our business. */
    fun since(c: Context) = prefs(c).getLong("since", Long.MAX_VALUE)

    /** Times only, never text: they let the user see how far a message got. */
    fun mark(c: Context, what: String, time: Long) {
        if (time > prefs(c).getLong(what, 0)) prefs(c).edit().putLong(what, time).apply()
    }

    private fun smsAppName(c: Context): String = try {
        Telephony.Sms.getDefaultSmsPackage(c)?.let { c.packageManager.getApplicationLabel(c.packageManager.getApplicationInfo(it, 0)).toString() }.orEmpty()
    } catch (_: PackageManager.NameNotFoundException) {
        ""
    }

    /** Android sometimes leaves a listener unconnected, e.g. after an update of the app. */
    fun reconnect(c: Context) {
        if (isOn(c) && !BankNotificationListener.connected && status(c)["allowed"] == true) {
            NotificationListenerService.requestRebind(ComponentName(c, BankNotificationListener::class.java))
        }
    }

    fun status(c: Context): Map<String, Any> = mapOf(
        "connected" to BankNotificationListener.connected,
        "smsApp" to smsAppName(c),
        "seen" to prefs(c).getLong("seen", 0),
        "found" to prefs(c).getLong("found", 0),
        "hidden" to prefs(c).getLong("hidden", 0),
        "allowed" to NotificationManagerCompat.getEnabledListenerPackages(c).contains(c.packageName),
        "on" to isOn(c),
        "apps" to prefs(c).getBoolean("apps", true),
        "email" to prefs(c).getBoolean("email", false),
        "offApps" to offApps(c).toList(),
        "lost" to prefs(c).getLong("lost", 0),
    )

    /** Payment apps the user has switched off one by one. */
    private fun offApps(c: Context): Set<String> = prefs(c).getStringSet("off_apps", null).orEmpty()

    fun configure(c: Context, on: Boolean, apps: Boolean, email: Boolean, offApps: Set<String>) {
        val edit = prefs(c).edit().putBoolean("on", on).putBoolean("apps", apps).putBoolean("email", email).putStringSet("off_apps", offApps)
        if (on && !isOn(c)) edit.putLong("since", System.currentTimeMillis())
        edit.apply()
    }

    /** What kind of app this is, or null if its notifications must be left alone. */
    fun originOf(c: Context, packageName: String): String? = when {
        packageName == Telephony.Sms.getDefaultSmsPackage(c) || packageName in smsApps -> "sms"
        packageName in moneyApps && prefs(c).getBoolean("apps", true) && packageName !in offApps(c) -> "app"
        packageName in emailApps && prefs(c).getBoolean("email", false) -> "email"
        else -> null
    }

    fun add(c: Context, text: String, sender: String, time: Long, origin: String, app: String = "", chat: Boolean = false): Boolean {
        val body = text.trim().take(MAX_LENGTH)
        if (!isFinancial(body)) return false
        val dir = File(c.filesDir, "bank_inbox").apply { mkdirs() }
        if ((dir.list()?.size ?: 0) >= MAX_WAITING) {
            mark(c, "lost", time)
            return false
        }
        val name = "%015d_%s".format(time, UUID.randomUUID())
        val json = JSONObject().put("text", body).put("sender", sender.take(80)).put("time", time).put("origin", origin).put("app", app).put("chat", chat)
        // Written aside and renamed, so that a half-written file is never read.
        val part = File(dir, "$name.part")
        FileOutputStream(part).use {
            it.write(json.toString().toByteArray())
            it.fd.sync() // Still there if the phone loses power now.
        }
        if (!part.renameTo(File(dir, "$name.json"))) {
            part.delete()
            return false
        }
        if (origin == "sms") mark(c, "found", time)
        onArrival?.invoke()
        return true
    }

    fun openAccessSettings(c: Context) {
        val all = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 30) {
            val own = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, ComponentName(c, BankNotificationListener::class.java).flattenToString())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                c.startActivity(own)
                return
            } catch (_: ActivityNotFoundException) {
                // Some phones only have the full list.
            }
        }
        c.startActivity(all)
    }
}
