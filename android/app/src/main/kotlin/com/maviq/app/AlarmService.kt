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
import android.os.IBinder
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log
import androidx.core.app.ServiceCompat
import org.json.JSONObject

/** Plays the phone's alarm sound over and over until it is stopped. */
class AlarmService : Service() {
    companion object {
        const val EXTRA_DUE = "due"
        private const val AGAIN = "again"
        private const val NOTIFICATION = 7

        private var running: AlarmService? = null

        fun ringing(): List<Int> = running?.due?.keys?.toList().orEmpty()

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
    private var focus: AudioFocusRequest? = null
    private val sound = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // A swiped-away notification comes back, or nothing could stop the sound.
        intent?.getStringArrayListExtra(EXTRA_DUE)?.forEach { s -> Reminder.of(JSONObject(s)).let { due[it.id] = it } }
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
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> player?.pause()
                }
            }.build()
        focus = request
        if (audio.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_DELAYED) play()
        @Suppress("DEPRECATION")
        getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 700, 900), 0), sound)
    }

    private fun play() {
        player?.let { return it.start() }
        for (type in listOf(RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_NOTIFICATION)) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(this, type) ?: RingtoneManager.getDefaultUri(type) ?: continue
            val p = MediaPlayer()
            try {
                p.setAudioAttributes(sound)
                p.setDataSource(this, uri)
                p.isLooping = true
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
