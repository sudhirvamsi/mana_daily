package com.maviq.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDateTime
import java.time.ZoneId

/** A reminder that sounds until its OK button is pressed. [tool] is the page, and after a ":" what "I took it" logs. */
data class Reminder(val id: Int, val title: String, val body: String, val tool: String, val at: Long) {
    val isWater get() = tool.substringBefore(':') == "water"

    fun toJson(): String = JSONObject().put("id", id).put("title", title).put("body", body).put("tool", tool).toString()

    companion object {
        fun of(o: JSONObject, at: Long = 0) = Reminder(o.getInt("id"), o.optString("title"), o.optString("body"), o.optString("tool"), at)
    }
}

/**
 * Rings the reminders that the Flutter side has planned in a file. Only the
 * next one is set in Android; when it fires, the one after it is set.
 */
object Alarms {
    private const val TAG = "MaviqAlarms"
    const val EXTRA_TOOL = "maviq_tool"
    const val SILENT_CHANNEL = "maviq_alarm"
    private const val SOUND_CHANNEL = "maviq_repeat_sound"
    private const val MISSED_CHANNEL = "maviq_missed"

    /** An older one, e.g. from while the phone was off, is shown without ringing. */
    private const val LATE = 15 * 60_000L

    /** The plan may be renewed in the background, where nobody tells us. */
    private const val LOOK_AGAIN = 6 * 3600_000L

    private fun prefs(c: Context) = c.getSharedPreferences("alarms", Context.MODE_PRIVATE)
    private fun alarms(c: Context) = c.getSystemService(AlarmManager::class.java)
    private fun canBeExact(c: Context) = Build.VERSION.SDK_INT < 31 || alarms(c).canScheduleExactAlarms()

    /** Times are local, so that 8:00 stays 8:00 in another time zone. */
    private fun plan(c: Context): List<Reminder> = try {
        val list = JSONArray(File(c.filesDir, "alarms.json").readText())
        List(list.length()) { i ->
            val o = list.getJSONObject(i)
            Reminder.of(o, LocalDateTime.parse(o.getString("at")).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli())
        }
    } catch (e: java.io.FileNotFoundException) {
        emptyList()
    } catch (e: Exception) {
        Log.w(TAG, "Unreadable plan: ${e.javaClass.simpleName}")
        emptyList()
    }

    /** Water comes many times a day, and only its newest reminder still counts. */
    private fun lastWater(list: List<Reminder>): List<Reminder> {
        val last = list.filter { it.isWater }.maxByOrNull { it.at }
        return list.filter { !it.isWater || it === last }
    }

    /** Rings what is due, then sets the next one. Safe to call at any time. */
    @Synchronized
    fun sync(c: Context) {
        val now = System.currentTimeMillis()
        val all = plan(c)
        // Never later than now, in case the clock was turned back.
        val done = minOf(prefs(c).getLong("done", now), now)
        prefs(c).edit().putLong("done", now).commit()
        val (late, due) = all.filter { it.at in (done + 1)..now }.partition { now - it.at > LATE }
        lastWater(late).forEach { showMissed(c, it) }
        if (due.isNotEmpty()) ring(c, lastWater(due))

        val next = all.filter { it.at > now }.minOfOrNull { it.at }
        val pending = PendingIntent.getBroadcast(c, 1, Intent(c, AlarmReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (next == null) {
            alarms(c).cancel(pending)
        } else {
            try {
                // As an alarm clock: the kind that battery saving delays least while the app is closed.
                if (canBeExact(c)) alarms(c).setAlarmClock(AlarmManager.AlarmClockInfo(next, show(c)), pending)
                else alarms(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
            } catch (e: SecurityException) {
                alarms(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
            }
        }
        val again = PendingIntent.getBroadcast(c, 2, Intent(c, AlarmReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        alarms(c).set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + LOOK_AGAIN, again)
    }

    /** What Android opens from its own display of the next alarm. */
    private fun show(c: Context): PendingIntent =
        PendingIntent.getActivity(c, 4, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun ring(c: Context, due: List<Reminder>) {
        createChannels(c)
        val manager = NotificationManagerCompat.from(c)
        // Without its notification there would be no way to stop the sound.
        if (!manager.areNotificationsEnabled()) return
        if (manager.getNotificationChannel(SILENT_CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return
        if (canBeExact(c)) {
            try {
                c.startForegroundService(Intent(c, AlarmService::class.java).putStringArrayListExtra(AlarmService.EXTRA_DUE, ArrayList(due.map { it.toJson() })))
                return
            } catch (e: Exception) {
                Log.w(TAG, "Service refused: ${e.javaClass.simpleName}")
            }
        }
        ringWithoutService(c, due)
    }

    /**
     * For when Android does not let the service start. The sound repeats too, but
     * Android itself ends it as soon as the notification panel is opened.
     */
    fun ringWithoutService(c: Context, due: List<Reminder>) {
        for (r in due) {
            val n = builder(c, SOUND_CHANNEL, listOf(r)).setAutoCancel(true).build()
            n.flags = n.flags or Notification.FLAG_INSISTENT
            post(c, r.id, n)
        }
    }

    private fun showMissed(c: Context, r: Reminder) {
        createChannels(c)
        post(c, r.id, NotificationCompat.Builder(c, MISSED_CHANNEL).setSmallIcon(R.drawable.ic_notification).setContentTitle(r.title).setContentText(r.body).setLargeIcon(picture(c, r))
            .setWhen(r.at).setShowWhen(true).setAutoCancel(true).setContentIntent(open(c, r)).build())
    }

    private fun post(c: Context, id: Int, n: Notification) {
        try {
            NotificationManagerCompat.from(c).notify(id, n)
        } catch (e: SecurityException) {
            Log.w(TAG, "Notifications are not allowed")
        }
    }

    /** Opens the page of the reminder. MainActivity then ends the sound. */
    private fun open(c: Context, r: Reminder, done: Boolean = false): PendingIntent = PendingIntent.getActivity(
        c, r.id,
        Intent(c, MainActivity::class.java).setAction(if (done) "com.maviq.app.REMINDER_DONE" else "com.maviq.app.REMINDER").putExtra(EXTRA_TOOL, if (done) "done ${r.tool}" else r.tool).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Shows what the reminder is for, beside its text. Drawn by tool/reminder_pictures_test.dart. */
    private fun picture(c: Context, r: Reminder) = when (r.tool.substringBefore(':')) {
        "todo" -> R.drawable.reminder_todo
        "medicine" -> R.drawable.reminder_medicine
        "payments" -> R.drawable.reminder_payments
        "birthdays" -> R.drawable.reminder_birthdays
        "water" -> R.drawable.reminder_water
        else -> null
    }?.let { BitmapFactory.decodeResource(c.resources, it) }

    /** One notification for everything that rings now. */
    fun builder(c: Context, channel: String, due: List<Reminder>): NotificationCompat.Builder {
        val first = due.first()
        val b = NotificationCompat.Builder(c, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setLargeIcon(picture(c, first))
            .setContentIntent(open(c, first))
            .addAction(0, c.getString(R.string.alarm_stop), if (channel == SILENT_CHANNEL) AlarmService.ok(c) else AlarmService.ok(c, first.id))
        if (due.size == 1) {
            if (first.tool.startsWith("medicine:")) b.addAction(0, c.getString(R.string.alarm_taken), open(c, first, done = true))
            if (first.tool.startsWith("water:")) b.addAction(0, c.getString(R.string.alarm_drank), open(c, first, done = true))
            return b.setContentTitle(first.title).setContentText(first.body).setStyle(NotificationCompat.BigTextStyle().bigText(first.body))
        }
        val lines = NotificationCompat.InboxStyle()
        due.forEach { lines.addLine(listOf(it.title, it.body).filter(String::isNotBlank).joinToString(" · ")) }
        return b.setContentTitle(c.getString(R.string.alarm_many, due.size)).setContentText(due.joinToString { it.title }).setStyle(lines)
    }

    fun createChannels(c: Context) {
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val manager = c.getSystemService(NotificationManager::class.java)
        // Had the alarm sound, which cannot be changed later.
        manager.deleteNotificationChannel("maviq_alarm_sound")
        manager.createNotificationChannels(
            listOf(
                // The service plays the sound itself.
                NotificationChannel(SILENT_CHANNEL, c.getString(R.string.alarm_channel), NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
                NotificationChannel(SOUND_CHANNEL, c.getString(R.string.alarm_channel_simple), NotificationManager.IMPORTANCE_HIGH).apply {
                    setSound(sound, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
                    enableVibration(true)
                },
                NotificationChannel(MISSED_CHANNEL, c.getString(R.string.alarm_channel_missed), NotificationManager.IMPORTANCE_DEFAULT),
            ),
        )
    }
}

/** The next reminder is due, or the phone restarted or its clock changed. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Alarms.sync(context.applicationContext)
}
