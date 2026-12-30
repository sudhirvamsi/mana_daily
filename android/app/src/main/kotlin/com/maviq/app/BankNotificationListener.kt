package com.maviq.app

import android.app.Notification
import android.content.res.Resources
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.core.app.NotificationCompat

/** Looks only at the phone's SMS app, plus payment and email apps if the user adds them. */
class BankNotificationListener : NotificationListenerService() {
    companion object {
        @Volatile private var running: BankNotificationListener? = null
        val connected get() = running != null

        /** Reads what is still showing, for anything that was missed. */
        fun catchUp() = running?.readShowing() ?: Unit
    }

    override fun onListenerDisconnected() {
        running = null
    }

    override fun onDestroy() {
        running = null
        super.onDestroy()
    }

    // What Android puts in place of a text that it hides from other apps.
    private val hiddenText by lazy {
        val id = Resources.getSystem().getIdentifier("redacted_notification_message", "string", "android")
        if (id == 0) null else Resources.getSystem().getString(id)
    }

    // Catches up on what is still showing after Android has restarted the service.
    override fun onListenerConnected() {
        running = this
        readShowing()
    }

    private fun readShowing() {
        if (!BankInbox.isOn(this)) return
        try {
            activeNotifications?.forEach(::read)
        } catch (e: RuntimeException) {
            Log.w("BankInbox", "Could not catch up: ${e.javaClass.simpleName}")
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = read(sbn)

    // Messages already handed over in this run, so that a chat with ten messages
    // does not store all ten again each time one arrives. The database is what
    // finally decides about repeats.
    private val seen = object : LinkedHashMap<Int, Unit>() {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Int, Unit>?) = size > 400
    }

    private fun read(sbn: StatusBarNotification) {
        try {
            if (!BankInbox.isOn(this) || sbn.isOngoing || sbn.packageName == packageName) return
            val n = sbn.notification
            val origin = BankInbox.originOf(this, sbn.packageName) ?: return
            // A summary repeats its children, but some phones post nothing else.
            if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0 && hasChildren(sbn)) return
            val title = n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            val chat = NotificationCompat.MessagingStyle.extractMessagingStyleFromNotification(n)
            if (chat != null && chat.messages.isNotEmpty()) {
                for (m in chat.messages) {
                    // The words alone, "has sent ₹500", do not say who paid.
                    val name = m.person?.name?.toString().orEmpty().ifBlank { title }
                    val words = m.text?.toString()
                    val whole = if (origin == "app" && words != null && name.isNotBlank() && !words.contains(name)) "$name\n$words" else words
                    offer(whole, name, m.timestamp, origin, sbn.packageName, true)
                }
            } else {
                val text = n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: n.extras.getCharSequence(Notification.EXTRA_TEXT)
                val whole = if (origin == "app") allText(n, title) else text?.toString()
                // An SMS app posts old chats again when a new one arrives; "when" stays put.
                offer(whole, title, if (n.`when` > 0) n.`when` else sbn.postTime, origin, sbn.packageName, false)
            }
        } catch (e: RuntimeException) {
            Log.w("BankInbox", "Notification skipped: ${e.javaClass.simpleName}") // Never log the text.
        }
    }

    /** Payment apps spread a payment over title and text: "RAVI KUMAR", "has sent ₹500 to your bank account". */
    private fun allText(n: Notification, title: String): String {
        val lines = n.extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.joinToString("\n")
        val parts = listOf(title, n.extras.getCharSequence(Notification.EXTRA_TEXT), n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT), lines)
            .mapNotNull { it?.toString()?.trim() }.filter { it.isNotEmpty() }.distinct()
        return parts.filter { p -> parts.none { it != p && it.contains(p) } }.joinToString("\n")
    }

    private fun hasChildren(summary: StatusBarNotification) = activeNotifications.orEmpty().any {
        it.packageName == summary.packageName && it.key != summary.key && it.groupKey == summary.groupKey
    }

    private fun offer(text: String?, sender: String, time: Long, origin: String, app: String, chat: Boolean) {
        if (text.isNullOrBlank() || time < BankInbox.since(this)) return
        if (origin == "sms") BankInbox.mark(this, if (text == hiddenText) "hidden" else "seen", time)
        val key = "$time|$text".hashCode()
        if (seen.containsKey(key)) return
        if (BankInbox.add(this, text, sender, time, origin, app, chat)) seen[key] = Unit
    }
}
