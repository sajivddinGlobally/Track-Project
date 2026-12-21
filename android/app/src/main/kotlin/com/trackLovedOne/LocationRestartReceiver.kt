package com.trackLovedOne

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class LocationRestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        Log.d(TAG, "Received broadcast: $action")

        if (!LocationServicePrefs.isEnabled(context) ||
            LocationServicePrefs.isExplicitlyStopped(context) ||
            LocationServicePrefs.getToken(context).isEmpty() ||
            !BackgroundLocationService.hasLocationPermission(context)
        ) {
            return
        }

        val serviceAction = if (action == ACTION_HEARTBEAT_ALARM) {
            BackgroundLocationService.ACTION_HEARTBEAT
        } else {
            BackgroundLocationService.ACTION_START
        }

        val started = BackgroundLocationService.startServiceSafely(context, serviceAction)
        if (!started) {
            Log.w(TAG, "Could not restart BackgroundLocationService from $action")
        }
    }

    companion object {
        private const val TAG = "LocationRestartReceiver"
        const val ACTION_RESTART_SERVICE = "com.trackLovedOne.action.RESTART_LOCATION_SERVICE"
        const val ACTION_HEARTBEAT_ALARM = "com.trackLovedOne.action.HEARTBEAT_LOCATION_ALARM"
    }
}
