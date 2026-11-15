package com.smartcampus.smart_campus_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "uniserve/foreground_notifications"
    private val notificationChannelId = "uniserve_messages"
    private val openAction = "com.smartcampus.smart_campus_app.OPEN_NOTIFICATION"
    private var notificationChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        notificationChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        notificationChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val id = call.argument<String>("id")
                    val kind = call.argument<String>("kind")
                    val title = call.argument<String>("title")
                    val body = call.argument<String>("body")
                    if (id.isNullOrBlank() || kind.isNullOrBlank() || title.isNullOrBlank() || body.isNullOrBlank()) {
                        result.error("INVALID_NOTIFICATION", "Notification fields are required", null)
                    } else {
                        showForegroundNotification(id, kind, title, body)
                        result.success(null)
                    }
                }
                "initialKind" -> {
                    result.success(intent?.takeIf { it.action == openAction }?.getStringExtra("kind"))
                    if (intent?.action == openAction) intent?.action = null
                }
                "clear" -> {
                    (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancelAll()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == openAction) {
            intent.getStringExtra("kind")?.let { notificationChannel?.invokeMethod("opened", it) }
            intent.action = null
        }
    }

    private fun showForegroundNotification(id: String, kind: String, title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(notificationChannelId, "Messages and updates", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val notificationId = id.hashCode() and Int.MAX_VALUE
        val launch = Intent(this, MainActivity::class.java).apply {
            action = openAction
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("kind", kind)
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            notificationId,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, notificationChannelId)
            .setSmallIcon(R.drawable.ic_notification_message)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()
        manager.notify(notificationId, notification)
    }
}
