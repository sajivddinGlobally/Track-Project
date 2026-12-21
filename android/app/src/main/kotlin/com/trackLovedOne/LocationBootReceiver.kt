package com.trackLovedOne

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat

/**
 * Restarts [LocationTrackingService] after device reboot or app update when
 * the user was logged in with location sharing enabled and still has permission.
 */
class LocationBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }

        if (!LocationTrackingService.isEnabled(context) ||
            !LocationTrackingService.hasLocationPermission(context)
        ) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val bgGranted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_BACKGROUND_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
            if (!bgGranted) return
        }

        try {
            val serviceIntent = Intent(context, LocationTrackingService::class.java).apply {
                this.action = LocationTrackingService.ACTION_START
            }
            ContextCompat.startForegroundService(context, serviceIntent)
            Log.i("LocationBootReceiver", "Restarted LocationTrackingService on $action")
        } catch (e: Exception) {
            Log.w("LocationBootReceiver", "Could not restart service on $action: ${e.message}")
        }
    }
}
