package com.trackLovedOne

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MainApplication.createNotificationChannels(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    val token = call.argument<String>("token")?.trim() ?: ""
                    val baseUrl = call.argument<String>("baseUrl")?.trim()
                    val sosStartedAtMs = (call.argument<Number>("sosStartedAtMs"))?.toLong() ?: 0L
                    val sosWindowMs = (call.argument<Number>("sosWindowMs"))?.toLong()
                        ?: LocationServicePrefs.DEFAULT_SOS_WINDOW_MS

                    if (token.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    LocationServicePrefs.saveStartConfig(
                        context = this,
                        token = token,
                        baseUrl = baseUrl,
                        sosStartedAtMs = sosStartedAtMs,
                        sosWindowMs = sosWindowMs,
                    )
                    val started = BackgroundLocationService.startServiceSafely(
                        this,
                        BackgroundLocationService.ACTION_START,
                    )
                    result.success(started)
                }

                "stopService" -> {
                    BackgroundLocationService.stopService(this)
                    result.success(true)
                }

                "syncToken" -> {
                    val token = call.argument<String>("token")?.trim() ?: ""
                    if (token.isEmpty()) {
                        BackgroundLocationService.stopService(this)
                    } else {
                        LocationServicePrefs.updateToken(this, token)
                    }
                    result.success(true)
                }

                "updateSosSession" -> {
                    val startedAtMs = (call.argument<Number>("startedAtMs"))?.toLong() ?: 0L
                    val windowMs = (call.argument<Number>("windowMs"))?.toLong()
                        ?: LocationServicePrefs.DEFAULT_SOS_WINDOW_MS
                    LocationServicePrefs.updateSosSession(this, startedAtMs, windowMs)
                    result.success(true)
                }

                "isServiceRunning" -> {
                    result.success(BackgroundLocationService.isRunning)
                }

                "isIgnoringBatteryOptimizations" -> {
                    result.success(isIgnoringBatteryOptimizations())
                }

                "requestIgnoreBatteryOptimizations" -> {
                    requestIgnoreBatteryOptimizations()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    @SuppressLint("BatteryLife")
    private fun requestIgnoreBatteryOptimizations() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        if (isIgnoringBatteryOptimizations()) return
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.trackLovedOne/background_location"
    }
}
