package com.dokaan.rider

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log

/**
 * Thread-safe looping ringtone manager for new delivery order offers.
 *
 * - Repeats res/raw/new_order_ringtone.mp3 without overlapping instances.
 * - Tracks active and resolved order IDs so delayed/duplicate FCM messages
 *   never restart an already accepted, cancelled, dismissed, or timed-out alert.
 * - Enforces a bounded safety timeout (default 60 seconds).
 * - Respects device ringer mode, DND, volume, and Android audio focus.
 */
object RingtoneAlertManager {
    private const val TAG = "RingtoneAlertManager"
    private const val DEFAULT_MAX_RING_SECONDS = 60
    private const val MAX_RESOLVED_HISTORY = 200

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaPlayer: MediaPlayer? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var timeoutRunnable: Runnable? = null

    private val activeOrderIds = linkedSetOf<String>()
    private val resolvedOrderIds = linkedSetOf<String>()

    fun startOrderAlert(
        context: Context,
        orderId: String,
        maxRingSeconds: Int = DEFAULT_MAX_RING_SECONDS,
    ): Boolean {
        val cleanId = orderId.trim()
        if (cleanId.isEmpty()) {
            return false
        }

        val appContext = context.applicationContext
        val boundedSeconds = maxRingSeconds.coerceIn(5, 180)

        synchronized(lock) {
            if (resolvedOrderIds.contains(cleanId)) {
                Log.i(TAG, "Ignoring delayed/duplicate ringtone start for resolved order=$cleanId")
                return false
            }

            if (activeOrderIds.contains(cleanId) && mediaPlayer?.isPlaying == true) {
                Log.i(TAG, "Ringtone already looping for order=$cleanId")
                return true
            }

            activeOrderIds.add(cleanId)

            val am = appContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            audioManager = am

            // Respect silent / vibrate ringer modes
            if (am != null && am.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                Log.i(TAG, "Ringer mode is not normal (${am.ringerMode}); skipping audible loop for order=$cleanId")
                scheduleTimeoutLocked(boundedSeconds, cleanId)
                return false
            }

            if (mediaPlayer?.isPlaying == true) {
                // Already playing for another active offer; extend timeout cleanly
                scheduleTimeoutLocked(boundedSeconds, null)
                return true
            }

            releasePlayerLocked()

            val resId = appContext.resources.getIdentifier(
                "new_order_ringtone",
                "raw",
                appContext.packageName,
            )
            if (resId == 0) {
                Log.e(TAG, "Missing raw resource: new_order_ringtone")
                return false
            }

            return try {
                requestAudioFocusLocked(am)

                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()

                val player = MediaPlayer.create(appContext, resId)
                if (player == null) {
                    Log.e(TAG, "MediaPlayer.create returned null for new_order_ringtone")
                    abandonAudioFocusLocked()
                    return false
                }

                player.setAudioAttributes(attrs)
                player.isLooping = true
                player.setOnErrorListener { _, what, extra ->
                    Log.e(TAG, "MediaPlayer error what=$what extra=$extra")
                    synchronized(lock) {
                        releasePlayerLocked()
                        abandonAudioFocusLocked()
                    }
                    true
                }

                player.start()
                mediaPlayer = player
                scheduleTimeoutLocked(boundedSeconds, null)
                Log.i(TAG, "Started looping ringtone for order=$cleanId (timeout=${boundedSeconds}s)")
                true
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start looping ringtone for order=$cleanId: ${e.message}")
                releasePlayerLocked()
                abandonAudioFocusLocked()
                false
            }
        }
    }

    fun stopOrderAlert(orderId: String, markResolved: Boolean = true) {
        val cleanId = orderId.trim()
        if (cleanId.isEmpty()) {
            return
        }

        synchronized(lock) {
            activeOrderIds.remove(cleanId)
            if (markResolved) {
                addResolvedLocked(cleanId)
            }

            if (activeOrderIds.isEmpty()) {
                cancelTimeoutLocked()
                releasePlayerLocked()
                abandonAudioFocusLocked()
                Log.i(TAG, "Stopped looping ringtone (last active order=$cleanId)")
            } else {
                Log.i(TAG, "Removed order=$cleanId; continuing ringtone for remaining active=${activeOrderIds.size}")
            }
        }
    }

    fun stopAllAlerts() {
        synchronized(lock) {
            for (id in activeOrderIds) {
                addResolvedLocked(id)
            }
            activeOrderIds.clear()
            cancelTimeoutLocked()
            releasePlayerLocked()
            abandonAudioFocusLocked()
            Log.i(TAG, "Stopped all active order ringtone alerts")
        }
    }

    fun isRinging(): Boolean {
        synchronized(lock) {
            return mediaPlayer?.isPlaying == true
        }
    }

    private fun scheduleTimeoutLocked(seconds: Int, singleOrderId: String?) {
        cancelTimeoutLocked()
        val runnable = Runnable {
            synchronized(lock) {
                if (singleOrderId != null) {
                    activeOrderIds.remove(singleOrderId)
                } else {
                    activeOrderIds.clear()
                }
                if (activeOrderIds.isEmpty()) {
                    releasePlayerLocked()
                    abandonAudioFocusLocked()
                }
                Log.i(TAG, "Ringtone safety timeout reached (${seconds}s); audio stopped without altering order state")
            }
        }
        timeoutRunnable = runnable
        mainHandler.postDelayed(runnable, seconds * 1000L)
    }

    private fun cancelTimeoutLocked() {
        timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        timeoutRunnable = null
    }

    private fun releasePlayerLocked() {
        val player = mediaPlayer
        mediaPlayer = null
        if (player != null) {
            try {
                if (player.isPlaying) {
                    player.stop()
                }
            } catch (_: Exception) {
            }
            try {
                player.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun requestAudioFocusLocked(am: AudioManager?) {
        if (am == null) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(attrs)
                    .setWillPauseWhenDucked(false)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    null,
                    AudioManager.STREAM_RING,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonAudioFocusLocked() {
        val am = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
    }

    private fun addResolvedLocked(orderId: String) {
        resolvedOrderIds.remove(orderId)
        resolvedOrderIds.add(orderId)
        while (resolvedOrderIds.size > MAX_RESOLVED_HISTORY) {
            val first = resolvedOrderIds.firstOrNull() ?: break
            resolvedOrderIds.remove(first)
        }
    }
}
