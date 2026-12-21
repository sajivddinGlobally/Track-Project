package com.trackLovedOne

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Keeps sending live location updates 24/7 even when the app is minimized,
 * swiped away from recents, screen is off (Doze), or after a device reboot
 * (when background location is enabled).
 *
 * Uses Android's built-in LocationManager + AlarmManager watchdog +
 * HttpURLConnection so it runs independently of the Flutter UI isolate.
 */
class LocationTrackingService : Service() {

    companion object {
        private const val TAG = "LocationTrackingSvc"
        const val PREFS_NAME = "track_loved_location_service"
        const val KEY_TOKEN = "token"
        const val KEY_BASE_URL = "base_url"
        const val KEY_ENABLED = "enabled"
        const val KEY_SOS_ACTIVE_UNTIL = "sos_active_until_ms"

        const val DEFAULT_BASE_URL = "https://api.tracklovedones.com"
        private const val CHANNEL_ID = "geolocator_channel"
        private const val NOTIFICATION_ID = 75419
        private const val ALARM_REQUEST_CODE = 75420

        const val ACTION_START = "com.trackLovedOne.action.START_LOCATION"
        const val ACTION_HEARTBEAT = "com.trackLovedOne.action.HEARTBEAT_LOCATION"
        const val ACTION_STOP = "com.trackLovedOne.action.STOP_LOCATION"

        private const val MIN_TIME_MS = 5_000L
        private const val MIN_DISTANCE_M = 5f
        private const val MIN_SEND_INTERVAL_MS = 3_000L
        private const val HEARTBEAT_INTERVAL_MS = 60_000L
        const val ALARM_INTERVAL_MS = 60_000L
        private const val RESTART_DELAY_MS = 3_000L
        private const val HEARTBEAT_SKIP_WINDOW_MS = 45_000L
        private const val STALE_LOCATION_MS = 120_000L
        private const val HTTP_TIMEOUT_MS = 12_000

        @Volatile
        var isRunning: Boolean = false
            private set

        fun saveConfig(context: Context, token: String, baseUrl: String) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_TOKEN, token)
                .putString(KEY_BASE_URL, baseUrl.ifBlank { DEFAULT_BASE_URL }.trimEnd('/'))
                .putBoolean(KEY_ENABLED, true)
                .apply()
        }

        fun clearConfig(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_ENABLED, false)
                .remove(KEY_TOKEN)
                .putLong(KEY_SOS_ACTIVE_UNTIL, 0L)
                .apply()
        }

        fun setSosActiveUntil(context: Context, activeUntilMs: Long) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putLong(KEY_SOS_ACTIVE_UNTIL, activeUntilMs)
                .apply()
        }

        fun isEnabled(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getBoolean(KEY_ENABLED, false) &&
                !prefs.getString(KEY_TOKEN, null).isNullOrBlank()
        }

        fun hasLocationPermission(context: Context): Boolean {
            val fine = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_FINE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
            val coarse = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
            return fine || coarse
        }

        private fun alarmPendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, LocationAlarmReceiver::class.java)
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            return PendingIntent.getBroadcast(context, ALARM_REQUEST_CODE, intent, flags)
        }

        fun scheduleNextAlarm(context: Context, delayMs: Long = ALARM_INTERVAL_MS) {
            if (!isEnabled(context) || !hasLocationPermission(context)) {
                cancelAlarm(context)
                return
            }
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val triggerAt = SystemClock.elapsedRealtime() + delayMs
            val pendingIntent = alarmPendingIntent(context)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                } else {
                    alarmManager.set(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to schedule watchdog alarm: ${e.message}")
            }
        }

        fun cancelAlarm(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            try {
                alarmManager.cancel(alarmPendingIntent(context))
            } catch (_: Exception) {
            }
        }

        fun startService(context: Context, token: String, baseUrl: String): Boolean {
            if (token.isBlank() || !hasLocationPermission(context)) return false
            saveConfig(context, token, baseUrl)
            scheduleNextAlarm(context, ALARM_INTERVAL_MS)
            val intent = Intent(context, LocationTrackingService::class.java).apply {
                action = ACTION_START
            }
            return try {
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (e: Exception) {
                Log.w(TAG, "Unable to start foreground service: ${e.message}")
                false
            }
        }

        fun stopService(context: Context) {
            clearConfig(context)
            cancelAlarm(context)
            val intent = Intent(context, LocationTrackingService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.stopService(intent)
            } catch (e: Exception) {
                Log.w(TAG, "Unable to stop service: ${e.message}")
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val uploadInFlight = AtomicBoolean(false)

    private var locationManager: LocationManager? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var updatesRegistered = false
    private var stoppedIntentionally = false

    private var lastSentLocation: Location? = null
    private var lastSentAtMs: Long = 0L

    private val locationListener = object : LocationListener {
        override fun onLocationChanged(location: Location) {
            handleLocation(location, force = false)
        }

        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
        override fun onProviderEnabled(provider: String) {}
        override fun onProviderDisabled(provider: String) {}
    }

    private val heartbeatRunnable = object : Runnable {
        override fun run() {
            if (!isEnabled(this@LocationTrackingService) ||
                !hasLocationPermission(this@LocationTrackingService)
            ) {
                stopTrackingAndSelf(cancelWatchdog = true)
                return
            }

            refreshWakeLock()
            registerLocationUpdates()
            performHeartbeatIfDue()
            mainHandler.postDelayed(this, HEARTBEAT_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        MainApplication.createNotificationChannels(this)
        locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        refreshWakeLock()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stoppedIntentionally = true
            stopTrackingAndSelf(cancelWatchdog = true)
            return START_NOT_STICKY
        }

        if (!isEnabled(this) || !hasLocationPermission(this)) {
            stoppedIntentionally = true
            stopTrackingAndSelf(cancelWatchdog = true)
            return START_NOT_STICKY
        }

        stoppedIntentionally = false
        val promoted = promoteToForeground()
        if (!promoted) {
            // Keep watchdog scheduled so it can retry when allowed.
            scheduleNextAlarm(this, ALARM_INTERVAL_MS)
            stopSelf()
            return START_NOT_STICKY
        }

        isRunning = true
        refreshWakeLock()
        registerLocationUpdates()
        scheduleNextAlarm(this, ALARM_INTERVAL_MS)

        if (intent?.action == ACTION_HEARTBEAT) {
            performHeartbeatIfDue()
        } else {
            // Push an initial point right away so the viewer immediately sees live status.
            val initial = getBestLastKnownLocation()
            if (initial != null) {
                handleLocation(initial, force = true)
            } else {
                requestSingleFreshFix()
            }
        }

        mainHandler.removeCallbacks(heartbeatRunnable)
        mainHandler.postDelayed(heartbeatRunnable, HEARTBEAT_INTERVAL_MS)

        // Restart automatically if the OS kills this service under memory pressure.
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Keep the foreground service alive and schedule a safety restart if OEM kills it.
        if (!stoppedIntentionally && isEnabled(this) && hasLocationPermission(this)) {
            scheduleNextAlarm(this, RESTART_DELAY_MS)
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacks(heartbeatRunnable)
        unregisterLocationUpdates()
        releaseWakeLock()
        executor.shutdownNow()
        if (!stoppedIntentionally && isEnabled(this) && hasLocationPermission(this)) {
            scheduleNextAlarm(this, RESTART_DELAY_MS)
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun performHeartbeatIfDue() {
        val elapsed = System.currentTimeMillis() - lastSentAtMs
        if (lastSentAtMs > 0L && elapsed < HEARTBEAT_SKIP_WINDOW_MS) {
            return
        }

        val loc = getBestLastKnownLocation() ?: lastSentLocation
        val isStale = loc == null || (System.currentTimeMillis() - loc.time) > STALE_LOCATION_MS
        if (isStale) {
            requestSingleFreshFix()
        }
        if (loc != null) {
            handleLocation(loc, force = true)
        }
    }

    private fun requestSingleFreshFix() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val manager = locationManager ?: return
        val provider = when {
            manager.isProviderEnabled(LocationManager.GPS_PROVIDER) -> LocationManager.GPS_PROVIDER
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
            else -> return
        }
        try {
            manager.getCurrentLocation(provider, null, mainExecutor) { fresh ->
                if (fresh != null) {
                    handleLocation(fresh, force = true)
                }
            }
        } catch (se: SecurityException) {
            Log.e(TAG, "getCurrentLocation permission revoked: ${se.message}")
            stoppedIntentionally = true
            stopTrackingAndSelf(cancelWatchdog = true)
        } catch (e: Exception) {
            Log.w(TAG, "getCurrentLocation failed: ${e.message}")
        }
    }

    private fun promoteToForeground(): Boolean {
        val notification = buildNotification()
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed: ${e.message}")
            false
        }
    }

    private fun buildNotification(): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, openAppIntent, pendingFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Track Loved")
            .setContentText("Sharing live location with your trusted network")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun registerLocationUpdates() {
        if (updatesRegistered) return
        val manager = locationManager ?: return
        try {
            if (manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                manager.requestLocationUpdates(
                    LocationManager.GPS_PROVIDER,
                    MIN_TIME_MS,
                    MIN_DISTANCE_M,
                    locationListener,
                    Looper.getMainLooper(),
                )
                updatesRegistered = true
            }
            if (manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                manager.requestLocationUpdates(
                    LocationManager.NETWORK_PROVIDER,
                    MIN_TIME_MS,
                    MIN_DISTANCE_M,
                    locationListener,
                    Looper.getMainLooper(),
                )
                updatesRegistered = true
            }
            if (manager.isProviderEnabled(LocationManager.PASSIVE_PROVIDER)) {
                manager.requestLocationUpdates(
                    LocationManager.PASSIVE_PROVIDER,
                    MIN_TIME_MS,
                    MIN_DISTANCE_M,
                    locationListener,
                    Looper.getMainLooper(),
                )
                updatesRegistered = true
            }
        } catch (se: SecurityException) {
            Log.e(TAG, "Location permission revoked: ${se.message}")
            stoppedIntentionally = true
            stopTrackingAndSelf(cancelWatchdog = true)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to register location updates: ${e.message}")
        }
    }

    private fun unregisterLocationUpdates() {
        if (!updatesRegistered) return
        try {
            locationManager?.removeUpdates(locationListener)
        } catch (e: Exception) {
            Log.w(TAG, "Failed removing updates: ${e.message}")
        } finally {
            updatesRegistered = false
        }
    }

    private fun getBestLastKnownLocation(): Location? {
        val manager = locationManager ?: return null
        val providers = listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER,
        )
        var best: Location? = null
        for (provider in providers) {
            try {
                val loc = manager.getLastKnownLocation(provider) ?: continue
                if (best == null || loc.time > best.time) {
                    best = loc
                }
            } catch (_: SecurityException) {
                return null
            } catch (_: Exception) {
            }
        }
        return best
    }

    private fun handleLocation(location: Location, force: Boolean) {
        val now = System.currentTimeMillis()
        val prev = lastSentLocation
        if (!force && prev != null) {
            val moved = prev.distanceTo(location)
            val elapsed = now - lastSentAtMs
            val isHeartbeatDue = elapsed >= HEARTBEAT_INTERVAL_MS
            if (!isHeartbeatDue && (moved < MIN_DISTANCE_M || elapsed < MIN_SEND_INTERVAL_MS)) {
                return
            }
        }

        if (executor.isShutdown || !uploadInFlight.compareAndSet(false, true)) return

        val snapshot = Location(location)
        val lat = snapshot.latitude
        val lng = snapshot.longitude

        executor.execute {
            try {
                val ok = sendUserLocation(lat, lng)
                if (ok) {
                    lastSentLocation = snapshot
                    lastSentAtMs = System.currentTimeMillis()
                }
                sendSosLocationIfActive(lat, lng)
            } finally {
                uploadInFlight.set(false)
            }
        }
    }

    private fun sendUserLocation(lat: Double, lng: Double): Boolean {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val token = prefs.getString(KEY_TOKEN, null)
        val baseUrl = prefs.getString(KEY_BASE_URL, DEFAULT_BASE_URL) ?: DEFAULT_BASE_URL
        if (!prefs.getBoolean(KEY_ENABLED, false) || token.isNullOrBlank()) {
            stoppedIntentionally = true
            mainHandler.post { stopTrackingAndSelf(cancelWatchdog = true) }
            return false
        }

        val body = JSONObject().apply {
            put(
                "location",
                JSONObject().apply {
                    put("type", "Point")
                    put("coordinates", JSONArray().put(lng).put(lat))
                },
            )
        }

        val code = executeJsonRequest(
            method = "PATCH",
            urlString = "$baseUrl/api/v1/auth/userprofile_update",
            token = token,
            bodyJson = body.toString(),
        )
        if (code == 401) {
            // Session expired or logged out; stop background tracking cleanly.
            Log.w(TAG, "Received 401 on location update; stopping service")
            stoppedIntentionally = true
            clearConfig(this)
            mainHandler.post { stopTrackingAndSelf(cancelWatchdog = true) }
            return false
        }
        return code in 200..299
    }

    private fun sendSosLocationIfActive(lat: Double, lng: Double) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val sosUntil = prefs.getLong(KEY_SOS_ACTIVE_UNTIL, 0L)
        if (sosUntil <= System.currentTimeMillis()) return

        val token = prefs.getString(KEY_TOKEN, null) ?: return
        val baseUrl = prefs.getString(KEY_BASE_URL, DEFAULT_BASE_URL) ?: DEFAULT_BASE_URL

        val body = JSONObject().apply {
            put("latitude", lat)
            put("longitude", lng)
        }

        val code = executeJsonRequest(
            method = "POST",
            urlString = "$baseUrl/api/v1/sos/update-location",
            token = token,
            bodyJson = body.toString(),
        )
        if (code in 400..499 && code != 401 && code != 429) {
            setSosActiveUntil(this, 0L)
        }
    }

    private fun executeJsonRequest(
        method: String,
        urlString: String,
        token: String,
        bodyJson: String,
    ): Int {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlString).openConnection() as HttpURLConnection).apply {
                requestMethod = method
                connectTimeout = HTTP_TIMEOUT_MS
                readTimeout = HTTP_TIMEOUT_MS
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Authorization", "Bearer $token")
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(bodyJson)
                writer.flush()
            }
            val code = conn.responseCode
            Log.d(TAG, "$method $urlString -> HTTP $code")
            code
        } catch (e: Exception) {
            Log.w(TAG, "$method $urlString failed: ${e.message}")
            -1
        } finally {
            conn?.disconnect()
        }
    }

    private fun stopTrackingAndSelf(cancelWatchdog: Boolean) {
        isRunning = false
        if (cancelWatchdog) {
            cancelAlarm(this)
        }
        mainHandler.removeCallbacks(heartbeatRunnable)
        unregisterLocationUpdates()
        releaseWakeLock()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(NOTIFICATION_ID)
        stopSelf()
    }

    private fun refreshWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            if (wakeLock == null) {
                wakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK,
                    "TrackLovedOnes::LocationTrackingWakeLock",
                ).apply {
                    setReferenceCounted(false)
                }
            }
            // Short renewing lease prevents permanent expiry after 1 hour.
            wakeLock?.acquire(2 * 60 * 1000L)
        } catch (e: Exception) {
            Log.w(TAG, "WakeLock acquire failed: ${e.message}")
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
    }
}
