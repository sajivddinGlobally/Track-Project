package com.trackLovedOne

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.content.ContextCompat

/**
 * Watchdog / heartbeat receiver fired by AlarmManager so live location
 * tracking survives Android Doze mode, app swipe-away, and OEM process kills
 * for 24+ hours when enabled.
 */
class LocationAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (!LocationTrackingService.isEnabled(context) ||
            !LocationTrackingService.hasLocationPermission(context)
        ) {
            LocationTrackingService.cancelAlarm(context)
            return
        }

        val serviceIntent = Intent(context, LocationTrackingService::class.java).apply {
            action = LocationTrackingService.ACTION_HEARTBEAT
        }
        try {
            ContextCompat.startForegroundService(context, serviceIntent)
        } catch (e: Exception) {
            Log.w("LocationAlarmReceiver", "Unable to wake service: ${e.message}")
            // Try again on next scheduled interval rather than giving up permanently.
            LocationTrackingService.scheduleNextAlarm(context, LocationTrackingService.ALARM_INTERVAL_MS)
        }
    }
}
