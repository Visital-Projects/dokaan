package com.dokaan.orderapp.dokaan_order_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/**
 * Native FirebaseMessagingService handling incoming seller order offers and
 * seller-scoped cancellations directly in Kotlin — without requiring MainActivity
 * or a live Flutter MethodChannel.
 *
 * Works in foreground, background, locked screen, and screen-off states
 * (subject to Android permissions, DND, ringer mode, and OEM battery policies).
 */
class DokaanMessagingService : FlutterFirebaseMessagingService() {

    companion object {
        private const val TAG = "SellerMessagingService"
        private const val CHANNEL_ID = "seller_new_order_ringtone_channel"
        private const val CHANNEL_NAME = "Seller New Order Alerts"
        private const val BASE_NOTIFICATION_ID = 200000
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        val data = remoteMessage.data
        val type = data["type"]?.trim()?.lowercase() ?: ""

        if (type == "seller_order_offer_cancelled") {
            handleOfferCancelled(data)
            return
        }

        if (type == "seller_new_order") {
            handleNewOrder(data, remoteMessage)
            return
        }

        super.onMessageReceived(remoteMessage)
    }

    private fun handleNewOrder(data: Map<String, String>, remoteMessage: RemoteMessage) {
        val orderIdStr = data["order_id"]?.trim() ?: ""
        val orderIdInt = orderIdStr.toIntOrNull() ?: 0
        val maxRingSeconds = data["max_ring_seconds"]?.toIntOrNull() ?: 60

        val title = data["title"]?.takeIf { it.isNotBlank() }
            ?: remoteMessage.notification?.title?.takeIf { it.isNotBlank() }
            ?: "Dokaan - New Order"
        val body = data["body"]?.takeIf { it.isNotBlank() }
            ?: remoteMessage.notification?.body?.takeIf { it.isNotBlank() }
            ?: if (orderIdStr.isNotEmpty()) {
                "New order received (#$orderIdStr). Open Dokaan Orders to respond."
            } else {
                "New order received. Open Dokaan Orders to respond."
            }

        Log.i(TAG, "SELLER_FCM_RECEIVED orderId=$orderIdStr maxRing=${maxRingSeconds}s")
        Log.i(TAG, "SELLER_FCM_PRIORITY orderId=$orderIdStr priority=${remoteMessage.priority} originalPriority=${remoteMessage.originalPriority}")

        // 1. Start Android 15+/16-compliant mediaPlayback foreground service so audio focus is granted.
        if (orderIdStr.isNotEmpty()) {
            try {
                Log.i(TAG, "SELLER_FGS_START_REQUESTED orderId=$orderIdStr")
                val fgsIntent = SellerRingtoneForegroundService.createStartIntent(
                    context = applicationContext,
                    orderId = orderIdStr,
                    title = title,
                    body = body,
                    maxRingSeconds = maxRingSeconds,
                )
                ContextCompat.startForegroundService(applicationContext, fgsIntent)
                return
            } catch (e: Exception) {
                Log.e(TAG, "SELLER_FGS_START_DENIED orderId=$orderIdStr exception=${e.javaClass.simpleName}: ${e.message}")
                // Fall back to direct notification post below
            }
        }

        // 2. Ensure seller notification channel exists and post branded Dokaan notification
        ensureChannelExists()

        val intent = Intent(applicationContext, MainActivity::class.java).apply {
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

        val notifId = if (orderIdInt > 0) BASE_NOTIFICATION_ID + orderIdInt else BASE_NOTIFICATION_ID
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            notifId,
            intent,
            pendingFlags,
        )

        val largeIcon = try {
            BitmapFactory.decodeResource(resources, R.drawable.ic_notification_large)
        } catch (_: Exception) {
            null
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setSilent(true) // Audio driven by RingtoneAlertManager to avoid overlapping playback
            .setContentIntent(pendingIntent)

        if (largeIcon != null) {
            builder.setLargeIcon(largeIcon)
        }

        try {
            NotificationManagerCompat.from(this).notify(notifId, builder.build())
            Log.i(TAG, "SELLER_NOTIFICATION_POSTED id=$notifId orderId=$orderIdStr channel=$CHANNEL_ID")
        } catch (se: SecurityException) {
            Log.w(TAG, "POST_NOTIFICATIONS permission not granted: ${se.message}")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to post native seller notification: ${e.message}")
        }
    }

    private fun handleOfferCancelled(data: Map<String, String>) {
        val orderIdStr = data["order_id"]?.trim() ?: ""
        val orderIdInt = orderIdStr.toIntOrNull() ?: 0
        Log.i(TAG, "Handling native seller order cancel: orderId=$orderIdStr reason=${data["reason"]}")

        if (orderIdStr.isNotEmpty()) {
            RingtoneAlertManager.stopOrderAlert(orderIdStr, markResolved = true)
            try {
                stopService(SellerRingtoneForegroundService.createStopIntent(applicationContext, orderIdStr))
            } catch (_: Exception) {
            }
        }

        if (orderIdInt > 0) {
            val notifId = BASE_NOTIFICATION_ID + orderIdInt
            try {
                NotificationManagerCompat.from(this).cancel(notifId)
                Log.i(TAG, "Cancelled native seller notification id=$notifId")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to cancel native seller notification id=$notifId: ${e.message}")
            }
        }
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
