package com.maviq.app

import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import org.json.JSONObject

/** Repeats the phone's notification sound until OK is pressed. */
class AlarmService : Service() {
    companion object {
        const val EXTRA_DUE = "due"
        private const val AGAIN = "again"
        private const val OK = "ok"
        private const val EXTRA_ID = "id"

        /** Silence between two plays. */
        private const val PAUSE = 1500L
        private const val NOTIFICATION = 7

        private var running: AlarmService? = null

        fun ringing(): List<Int> = running?.due?.keys?.toList().orEmpty()

        /** The OK button: ends the sound without opening the app. [id] is a notification to take away with it. */
        fun ok(c: Context, id: Int = NOTIFICATION): PendingIntent = PendingIntent.getService(
            c, id,
            Intent(c, AlarmService::class.java).setAction(OK).putExtra(EXTRA_ID, id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        /** These were answered in the app. */
        fun answered(ids: Collection<Int>) {
            running?.drop(ids)
        }

        /** Silent at once: Android ends the service only after the app has opened. */
        fun stop(c: Context) {
            running?.silence()
            c.stopService(Intent(c, AlarmService::class.java))
        }
    }

    private fun drop(ids: Collection<Int>) {
        due.keys.removeAll(ids.toSet())
        // Shows what is left, or ends.
        if (due.isEmpty()) stop(this) else startService(Intent(this, AlarmService::class.java).setAction(AGAIN))
    }

    private val due = LinkedHashMap<Int, Reminder>()
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())
    private var focus: AudioFocusRequest? = null
    private val sound = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == OK) {
            NotificationManagerCompat.from(this).cancel(intent.getIntExtra(EXTRA_ID, NOTIFICATION))
            silence()
            stopSelf()
            return START_NOT_STICKY
        }
        // A swiped-away notification comes back, or nothing could stop the sound.
        intent?.getStringArrayListExtra(EXTRA_DUE)?.map { Reminder.of(JSONObject(it)) }?.forEach { r ->
            // The next water reminder takes the place of an unanswered one.
            if (r.isWater) due.values.removeAll { it.isWater }
            due[r.id] = r
        }
        if (due.isEmpty()) {
            stopSelf()
            return START_NOT_STICKY
        }
        val swiped = PendingIntent.getService(this, 3, Intent(this, AlarmService::class.java).setAction(AGAIN), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = Alarms.builder(this, Alarms.SILENT_CHANNEL, due.values.toList()).setOngoing(true).setDeleteIntent(swiped).build()
        try {
            ServiceCompat.startForeground(this, NOTIFICATION, n, if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED else 0)
        } catch (e: Exception) {
            Log.w("MaviqAlarms", "Foreground refused: ${e.javaClass.simpleName}")
            Alarms.ringWithoutService(this, due.values.toList())
            stopSelf()
            return START_NOT_STICKY
        }
        if (focus == null) start()
        return START_REDELIVER_INTENT
    }

    private fun start() {
        running = this
        val audio = getSystemService(AudioManager::class.java)
        // Silent during a phone call, and on again after it.
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(sound)
            .setAcceptsDelayedFocusGain(true)
            .setOnAudioFocusChangeListener { change ->
                when (change) {
                    AudioManager.AUDIOFOCUS_GAIN -> play()
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                        handler.removeCallbacksAndMessages(null)
                        player?.pause()
                    }
                }
            }.build()
        focus = request
        if (audio.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_DELAYED) play()
        @Suppress("DEPRECATION")
        getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 400, 2600), 0), sound)
    }

    private fun play() {
        player?.let { return it.start() }
        for (type in listOf(RingtoneManager.TYPE_NOTIFICATION, RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE)) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(this, type) ?: RingtoneManager.getDefaultUri(type) ?: continue
            val p = MediaPlayer()
            try {
                p.setAudioAttributes(sound)
                p.setDataSource(this, uri)
                p.setOnCompletionListener { handler.postDelayed({ player?.start() }, PAUSE) }
                p.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
                p.prepare()
                p.start()
                player = p
                return
            } catch (e: Exception) {
                p.release()
            }
        }
        Log.w("MaviqAlarms", "No sound could be played")
    }

    private fun silence() {
        handler.removeCallbacksAndMessages(null)
        player?.release()
        player = null
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        focus = null
        getSystemService(Vibrator::class.java)?.cancel()
        due.clear()
    }

    override fun onDestroy() {
        silence()
        running = null
        super.onDestroy()
    }
}
