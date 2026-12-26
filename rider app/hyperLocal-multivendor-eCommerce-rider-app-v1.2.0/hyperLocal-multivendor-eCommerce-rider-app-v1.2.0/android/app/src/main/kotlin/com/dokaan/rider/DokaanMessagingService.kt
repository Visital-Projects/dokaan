package com.dokaan.rider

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
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/**
 * Native FirebaseMessagingService subclass that handles new delivery order
 * offers and cancellations directly in Kotlin — without depending on
 * MainActivity or a Flutter MethodChannel being alive.
 *
 * Works in foreground, background, and locked-screen states (subject to
 * Android notification permissions, DND, ringer mode, and OS restrictions).
 */
class DokaanMessagingService : FlutterFirebaseMessagingService() {

    companion object {
        private const val TAG = "DokaanMessagingService"
        private const val CHANNEL_ID = "new_order_ringtone_channel"
        private const val CHANNEL_NAME = "New Order Alerts"
        private const val BASE_NOTIFICATION_ID = 100000
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        val data = remoteMessage.data
        val type = data["type"]?.trim()?.lowercase() ?: ""

        if (type == "order_offer_cancelled") {
            handleOfferCancelled(data)
            return
        }

        if (type == "order_ready_for_pickup" || type == "new_order_offer") {
            handleNewOrderOffer(data, remoteMessage)
            return
        }

        // Delegate all other notifications to FlutterFire unchanged
        super.onMessageReceived(remoteMessage)
    }

    private fun handleNewOrderOffer(data: Map<String, String>, remoteMessage: RemoteMessage) {
        val orderIdStr = data["order_id"]?.trim() ?: ""
        val orderIdInt = orderIdStr.toIntOrNull() ?: 0
        val maxRingSeconds = data["max_ring_seconds"]?.toIntOrNull() ?: 60

        val title = data["title"]?.takeIf { it.isNotBlank() }
            ?: remoteMessage.notification?.title?.takeIf { it.isNotBlank() }
            ?: "New Order Available!"
        val body = data["body"]?.takeIf { it.isNotBlank() }
            ?: data["message"]?.takeIf { it.isNotBlank() }
            ?: remoteMessage.notification?.body?.takeIf { it.isNotBlank() }
            ?: if (orderIdStr.isNotEmpty()) "Order #$orderIdStr is ready for pickup" else "A new delivery order is available."

        Log.i(TAG, "Handling native order offer: orderId=$orderIdStr maxRing=${maxRingSeconds}s")

        // 1. Start native looping ringtone directly (no MainActivity/MethodChannel required)
        if (orderIdStr.isNotEmpty()) {
            RingtoneAlertManager.startOrderAlert(
                context = applicationContext,
                orderId = orderIdStr,
                maxRingSeconds = maxRingSeconds,
            )
        }

        // 2. Ensure channel exists and display branded Dokaan notification
        ensureChannelExists()

        val intent = Intent(applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("notification_type", data["type"] ?: "order_ready_for_pickup")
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
            .setSilent(true) // Audio is driven by RingtoneAlertManager to avoid overlapping playback
            .setContentIntent(pendingIntent)

        if (largeIcon != null) {
            builder.setLargeIcon(largeIcon)
        }

        try {
            NotificationManagerCompat.from(this).notify(notifId, builder.build())
            Log.i(TAG, "Posted native branded notification id=$notifId for order=$orderIdStr")
        } catch (se: SecurityException) {
            Log.w(TAG, "POST_NOTIFICATIONS permission not granted: ${se.message}")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to post native notification: ${e.message}")
        }
    }

    private fun handleOfferCancelled(data: Map<String, String>) {
        val orderIdStr = data["order_id"]?.trim() ?: ""
        val orderIdInt = orderIdStr.toIntOrNull() ?: 0
        Log.i(TAG, "Handling native order offer cancel: orderId=$orderIdStr reason=${data["reason"]}")

        if (orderIdStr.isNotEmpty()) {
            RingtoneAlertManager.stopOrderAlert(orderIdStr, markResolved = true)
        }

        if (orderIdInt > 0) {
            val notifId = BASE_NOTIFICATION_ID + orderIdInt
            try {
                NotificationManagerCompat.from(this).cancel(notifId)
                Log.i(TAG, "Cancelled native notification id=$notifId")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to cancel native notification id=$notifId: ${e.message}")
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
                    description = "High-priority alerts for new delivery orders."
                    enableVibration(true)
                }
                manager.createNotificationChannel(channel)
            }
        }
    }
}
