package com.example.swk_harvest

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    // Push notifications from the server use this channel (see
    // backend/src/utils/push.js). High importance = pops up on screen.
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "swkharvest_updates",
            "Orders & messages",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "New orders, payments, order updates, reviews and chat messages"
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
