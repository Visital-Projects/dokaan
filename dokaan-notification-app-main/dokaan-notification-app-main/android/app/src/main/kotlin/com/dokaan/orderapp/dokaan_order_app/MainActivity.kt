package com.dokaan.orderapp.dokaan_order_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val RINGTONE_CHANNEL = "com.dokaan.orders/ringtone_alert"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RINGTONE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startOrderRingtone" -> {
                        val orderId = call.argument<String>("order_id") ?: ""
                        val maxSeconds = call.argument<Int>("max_ring_seconds") ?: 60
                        val started = RingtoneAlertManager.startOrderAlert(
                            context = applicationContext,
                            orderId = orderId,
                            maxRingSeconds = maxSeconds,
                        )
                        result.success(started)
                    }
                    "stopOrderRingtone" -> {
                        val orderId = call.argument<String>("order_id") ?: ""
                        RingtoneAlertManager.stopOrderAlert(orderId, markResolved = true)
                        result.success(true)
                    }
                    "stopAllRingtones" -> {
                        RingtoneAlertManager.stopAllAlerts()
                        result.success(true)
                    }
                    "isRinging" -> {
                        result.success(RingtoneAlertManager.isRinging())
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
