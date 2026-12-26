package com.manadaily.app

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
                    offer(m.text?.toString(), m.person?.name?.toString().orEmpty().ifBlank { title }, m.timestamp, origin)
                }
            } else {
                val text = n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: n.extras.getCharSequence(Notification.EXTRA_TEXT)
                // An SMS app posts old chats again when a new one arrives; "when" stays put.
                offer(text?.toString(), title, if (n.`when` > 0) n.`when` else sbn.postTime, origin)
            }
        } catch (e: RuntimeException) {
            Log.w("BankInbox", "Notification skipped: ${e.javaClass.simpleName}") // Never log the text.
        }
    }

    private fun hasChildren(summary: StatusBarNotification) = activeNotifications.orEmpty().any {
        it.packageName == summary.packageName && it.key != summary.key && it.groupKey == summary.groupKey
    }

    private fun offer(text: String?, sender: String, time: Long, origin: String) {
        if (text.isNullOrBlank() || time < BankInbox.since(this)) return
        if (origin == "sms") BankInbox.mark(this, if (text == hiddenText) "hidden" else "seen", time)
        val key = "$time|$text".hashCode()
        if (seen.containsKey(key)) return
        if (BankInbox.add(this, text, sender, time, origin)) seen[key] = Unit
    }
}
