package com.trackLovedOne

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val locationChannel = "com.trackLovedOne/background_location"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MainApplication.createNotificationChannels(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, locationChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val token = call.argument<String>("token").orEmpty()
                        val baseUrl = call.argument<String>("baseUrl")
                            ?: LocationTrackingService.DEFAULT_BASE_URL
                        val started = LocationTrackingService.startService(
                            applicationContext,
                            token,
                            baseUrl,
                        )
                        result.success(started)
                    }
                    "stop" -> {
                        LocationTrackingService.stopService(applicationContext)
                        result.success(true)
                    }
                    "syncSos" -> {
                        val activeUntilMs = call.argument<Number>("activeUntilMs")?.toLong() ?: 0L
                        LocationTrackingService.setSosActiveUntil(applicationContext, activeUntilMs)
                        result.success(true)
                    }
                    "isRunning" -> {
                        result.success(LocationTrackingService.isRunning)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
