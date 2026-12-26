package com.dokaan.orderapp.dokaan_order_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.BitmapFactory
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Android 15+/16-compliant non-exported mediaPlayback foreground service
 * for looping incoming seller order alerts.
 *
 * Promotes to foreground BEFORE requesting audio focus so Android 15+/16
 * (targetSdk 36) grants AUDIOFOCUS_REQUEST_GRANTED and plays audible audio
 * even when the Seller App is minimized, another app is open, or the screen
 * is locked.
 */
class SellerRingtoneForegroundService : Service() {

    companion object {
        private const val TAG = "SellerRingtoneFGS"
        const val CHANNEL_ID = "seller_new_order_ringtone_channel"
        private const val CHANNEL_NAME = "Seller New Order Alerts"
        private const val BASE_NOTIFICATION_ID = 200000

        const val ACTION_START = "com.dokaan.orderapp.ACTION_START_RINGTONE"
        const val ACTION_STOP = "com.dokaan.orderapp.ACTION_STOP_RINGTONE"
        const val ACTION_STOP_ALL = "com.dokaan.orderapp.ACTION_STOP_ALL_RINGTONES"

        const val EXTRA_ORDER_ID = "order_id"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_MAX_RING_SECONDS = "max_ring_seconds"

        fun createStartIntent(
            context: Context,
            orderId: String,
            title: String,
            body: String,
            maxRingSeconds: Int,
        ): Intent {
            return Intent(context, SellerRingtoneForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_ORDER_ID, orderId)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_MAX_RING_SECONDS, maxRingSeconds)
            }
        }

        fun createStopIntent(context: Context, orderId: String): Intent {
            return Intent(context, SellerRingtoneForegroundService::class.java).apply {
                action = ACTION_STOP
                putExtra(EXTRA_ORDER_ID, orderId)
            }
        }
    }

    private var currentForegroundNotifId: Int = BASE_NOTIFICATION_ID

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_STOP_ALL
        val orderIdStr = intent?.getStringExtra(EXTRA_ORDER_ID)?.trim() ?: ""

        when (action) {
            ACTION_START -> handleStart(intent, orderIdStr)
            ACTION_STOP -> handleStop(orderIdStr)
            ACTION_STOP_ALL -> handleStopAll()
        }

        return START_NOT_STICKY
    }

    private fun handleStart(intent: Intent?, orderIdStr: String) {
        val orderIdInt = orderIdStr.toIntOrNull() ?: 0
        val maxRingSeconds = intent?.getIntExtra(EXTRA_MAX_RING_SECONDS, 60) ?: 60
        val title = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
            ?: "Dokaan - New Order"
        val body = intent?.getStringExtra(EXTRA_BODY)?.takeIf { it.isNotBlank() }
            ?: if (orderIdStr.isNotEmpty()) {
                "New order received (#$orderIdStr). Open Dokaan Orders to respond."
            } else {
                "New order received. Open Dokaan Orders to respond."
            }

        ensureChannelExists()

        val notifId = if (orderIdInt > 0) BASE_NOTIFICATION_ID + orderIdInt else BASE_NOTIFICATION_ID
        currentForegroundNotifId = notifId
        val notification = buildNotification(orderIdStr, notifId, title, body)

        try {
            val fgsType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            } else {
                0
            }
            ServiceCompat.startForeground(this, notifId, notification, fgsType)
            Log.i(TAG, "SELLER_FGS_STARTED id=$notifId orderId=$orderIdStr type=mediaPlayback")
        } catch (e: Exception) {
            Log.e(TAG, "SELLER_FGS_START_DENIED orderId=$orderIdStr exception=${e.javaClass.simpleName}: ${e.message}")
            stopSelf()
            return
        }

        // Now that the service is running in foreground with mediaPlayback type,
        // request audio focus and start looping ringtone.
        val started = if (orderIdStr.isNotEmpty()) {
            RingtoneAlertManager.startOrderAlert(
                context = applicationContext,
                orderId = orderIdStr,
                maxRingSeconds = maxRingSeconds,
                onAlertFinished = { detachAndStop(removeNotification = false) },
            )
        } else {
            false
        }

        if (!started && !RingtoneAlertManager.isRinging()) {
            // Keep visible notification posted, detach and release FGS cleanly
            detachAndStop(removeNotification = false)
        }
    }

    private fun handleStop(orderIdStr: String) {
        if (orderIdStr.isNotEmpty()) {
            RingtoneAlertManager.stopOrderAlert(orderIdStr, markResolved = true)
        }
        if (!RingtoneAlertManager.isRinging()) {
            detachAndStop(removeNotification = true)
        }
    }

    private fun handleStopAll() {
        RingtoneAlertManager.stopAllAlerts()
        detachAndStop(removeNotification = true)
    }

    private fun detachAndStop(removeNotification: Boolean) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(
                    if (removeNotification) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH
                )
            } else {
                @Suppress("DEPRECATION")
                stopForeground(removeNotification)
            }
        } catch (e: Exception) {
            Log.w(TAG, "stopForeground warning: ${e.message}")
        }
        Log.i(TAG, "SELLER_FGS_STOPPED removeNotification=$removeNotification")
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        Log.i(TAG, "SELLER_FGS_ON_TASK_REMOVED notifId=$currentForegroundNotifId isRinging=${RingtoneAlertManager.isRinging()}")
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        super.onDestroy()
    }

    private fun buildNotification(
        orderIdStr: String,
        notifId: Int,
        title: String,
        body: String,
    ) = run {
        val launchIntent = Intent(applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("notification_type", "seller_new_order")
            putExtra("order_id", orderIdStr)
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            notifId,
            launchIntent,
            pendingFlags,
        )
        val largeIcon = try {
            BitmapFactory.decodeResource(resources, R.drawable.ic_notification_large)
        } catch (_: Exception) {
            null
        }
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setSilent(true)
            .setContentIntent(pendingIntent)
            .apply {
                if (largeIcon != null) setLargeIcon(largeIcon)
            }
            .build()
    }

    private fun ensureChannelExists() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "High-priority alerts for incoming seller orders."
                    enableVibration(true)
                    setSound(null, null)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }
}
