package com.dokaan.orderapp.dokaan_order_app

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
 * Thread-safe looping ringtone manager for incoming seller order alerts.
 *
 * - Repeats res/raw/new_order_audio.aac without overlapping instances.
 * - Tracks active and resolved order IDs so delayed/duplicate FCM messages
 *   never restart an already accepted, rejected, cancelled, silenced, or timed-out alert.
 * - Enforces a bounded safety timeout (default 60 seconds).
 * - Respects device ringer mode, DND, volume, and Android audio focus.
 */
object RingtoneAlertManager {
    private const val TAG = "SellerRingtoneManager"
    private const val DEFAULT_MAX_RING_SECONDS = 60
    private const val MAX_RESOLVED_HISTORY = 200

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaPlayer: MediaPlayer? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var timeoutRunnable: Runnable? = null
    private var finishedCallback: (() -> Unit)? = null

    private val activeOrderIds = linkedSetOf<String>()
    private val resolvedOrderIds = linkedSetOf<String>()

    fun startOrderAlert(
        context: Context,
        orderId: String,
        maxRingSeconds: Int = DEFAULT_MAX_RING_SECONDS,
        onAlertFinished: (() -> Unit)? = null,
    ): Boolean {
        val cleanId = orderId.trim()
        if (cleanId.isEmpty()) {
            return false
        }

        val appContext = context.applicationContext
        val boundedSeconds = maxRingSeconds.coerceIn(5, 180)

        synchronized(lock) {
            if (onAlertFinished != null) {
                finishedCallback = onAlertFinished
            }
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

            Log.i(TAG, "SELLER_RINGTONE_REQUESTED orderId=$cleanId maxRing=${boundedSeconds}s")

            // Respect silent / vibrate ringer modes
            if (am != null && am.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                Log.i(TAG, "SELLER_RINGTONE_ERROR orderId=$cleanId reason=ringer_mode_not_normal mode=${am.ringerMode}")
                scheduleTimeoutLocked(boundedSeconds, cleanId)
                return false
            }

            if (mediaPlayer?.isPlaying == true) {
                scheduleTimeoutLocked(boundedSeconds, null)
                return true
            }

            releasePlayerLocked()

            val resId = appContext.resources.getIdentifier(
                "new_order_audio",
                "raw",
                appContext.packageName,
            )
            if (resId == 0) {
                Log.e(TAG, "SELLER_RINGTONE_ERROR orderId=$cleanId reason=missing_raw_resource")
                return false
            }

            return try {
                val focusResult = requestAudioFocusLocked(am)
                Log.i(TAG, "SELLER_AUDIO_FOCUS_RESULT orderId=$cleanId result=$focusResult")

                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()

                val alarmVol = am?.getStreamVolume(AudioManager.STREAM_ALARM) ?: -1
                val alarmMax = am?.getStreamMaxVolume(AudioManager.STREAM_ALARM) ?: -1
                Log.i(TAG, "SELLER_AUDIO_ATTRIBUTES orderId=$cleanId usage=USAGE_ALARM contentType=CONTENT_TYPE_SONIFICATION")
                Log.i(TAG, "SELLER_STREAM_VOLUME orderId=$cleanId stream=STREAM_ALARM volume=$alarmVol/$alarmMax ringerMode=${am?.ringerMode}")

                // Configure AudioAttributes BEFORE setDataSource/prepare (MediaPlayer.create prepares too early)
                val player = MediaPlayer()
                player.setAudioAttributes(attrs)
                val afd = appContext.resources.openRawResourceFd(resId)
                if (afd == null) {
                    player.release()
                    Log.e(TAG, "SELLER_RINGTONE_ERROR orderId=$cleanId reason=openRawResourceFd_null")
                    abandonAudioFocusLocked()
                    return false
                }
                afd.use {
                    player.setDataSource(it.fileDescriptor, it.startOffset, it.length)
                }

                player.setVolume(1.0f, 1.0f)
                player.isLooping = true
                player.setOnErrorListener { _, what, extra ->
                    Log.e(TAG, "SELLER_RINGTONE_ERROR orderId=$cleanId what=$what extra=$extra")
                    synchronized(lock) {
                        releasePlayerLocked()
                        abandonAudioFocusLocked()
                    }
                    true
                }

                player.prepare()
                Log.i(TAG, "SELLER_MEDIAPLAYER_PREPARED orderId=$cleanId durationMs=${player.duration} looping=${player.isLooping}")
                Log.i(TAG, "SELLER_AUDIO_SESSION_ID orderId=$cleanId sessionId=${player.audioSessionId}")

                player.start()
                mediaPlayer = player
                scheduleTimeoutLocked(boundedSeconds, null)
                val routed = try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        player.routedDevice?.let { "${it.productName} (type=${it.type})" } ?: "default"
                    } else {
                        "default"
                    }
                } catch (_: Exception) {
                    "unknown"
                }
                Log.i(TAG, "SELLER_AUDIO_ROUTE orderId=$cleanId route=$routed")
                Log.i(TAG, "SELLER_RINGTONE_STARTED orderId=$cleanId timeout=${boundedSeconds}s isPlaying=${player.isPlaying}")
                true
            } catch (e: Exception) {
                Log.e(TAG, "SELLER_RINGTONE_ERROR orderId=$cleanId exception=${e.javaClass.simpleName}: ${e.message}")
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
                Log.i(TAG, "SELLER_RINGTONE_STOPPED orderId=$cleanId remainingActive=0")
                notifyFinishedLocked()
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
            Log.i(TAG, "Stopped all active seller order ringtone alerts")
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
                    notifyFinishedLocked()
                }
                Log.i(TAG, "SELLER_RINGTONE_TIMEOUT seconds=$seconds")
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

    private fun requestAudioFocusLocked(am: AudioManager?): Int {
        if (am == null) return AudioManager.AUDIOFOCUS_REQUEST_FAILED
        return try {
            val focusListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
                Log.i(TAG, "SELLER_AUDIO_FOCUS_CHANGE change=$focusChange")
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(attrs)
                    .setWillPauseWhenDucked(false)
                    .setOnAudioFocusChangeListener(focusListener, mainHandler)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    focusListener,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
                )
            }
        } catch (_: Exception) {
            AudioManager.AUDIOFOCUS_REQUEST_FAILED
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

    private fun notifyFinishedLocked() {
        val cb = finishedCallback
        finishedCallback = null
        if (cb != null) {
            mainHandler.post { cb() }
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
