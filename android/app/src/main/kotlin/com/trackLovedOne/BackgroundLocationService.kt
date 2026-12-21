package com.trackLovedOne

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class BackgroundLocationService : Service() {

    private lateinit var fusedLocationClient: FusedLocationProviderClient
    private val mainHandler = Handler(Looper.getMainLooper())
    private val networkExecutor = Executors.newSingleThreadExecutor()
    private val isRequestingUpdates = AtomicBoolean(false)
    private var wakeLock: PowerManager.WakeLock? = null

    @Volatile
    private var lastKnownLat: Double = 0.0

    @Volatile
    private var lastKnownLng: Double = 0.0

    @Volatile
    private var hasLastKnown: Boolean = false

    @Volatile
    private var explicitStopRequested: Boolean = false

    private val locationCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val location = result.lastLocation ?: return
            lastKnownLat = location.latitude
            lastKnownLng = location.longitude
            hasLastKnown = true
            handlePositionUpdate(location.latitude, location.longitude, isHeartbeat = false)
        }
    }

    private val heartbeatRunnable = object : Runnable {
        override fun run() {
            if (!LocationServicePrefs.isEnabled(this@BackgroundLocationService)) {
                return
            }
            triggerHeartbeat()
            mainHandler.postDelayed(this, HEARTBEAT_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        ensureNotificationChannel(this)
        fusedLocationClient = LocationServices.getFusedLocationProviderClient(this)
        if (LocationServicePrefs.hasLastSentLocation(this)) {
            lastKnownLat = LocationServicePrefs.getLastLat(this)
            lastKnownLng = LocationServicePrefs.getLastLng(this)
            hasLastKnown = true
        }
        acquireWakeLock()
        Log.d(TAG, "BackgroundLocationService created")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action

        if (action == ACTION_STOP) {
            explicitStopRequested = true
            LocationServicePrefs.markExplicitlyStopped(this)
            cancelScheduledAlarms(this)
            stopLocationUpdates()
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        val enabled = LocationServicePrefs.isEnabled(this)
        val token = LocationServicePrefs.getToken(this)
        if (!enabled || token.isEmpty() || !hasLocationPermission(this)) {
            Log.w(TAG, "Cannot run service: enabled=$enabled, hasToken=${token.isNotEmpty()}, hasPerm=${hasLocationPermission(this)}")
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        if (!promoteToForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }

        startLocationUpdates()
        scheduleHeartbeatLoop()
        scheduleNextAlarmHeartbeat(this)

        if (action == ACTION_HEARTBEAT) {
            triggerHeartbeat()
        } else {
            fetchInitialLocation()
        }

        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (!explicitStopRequested && LocationServicePrefs.isEnabled(this) &&
            LocationServicePrefs.getToken(this).isNotEmpty() &&
            hasLocationPermission(this)
        ) {
            Log.d(TAG, "App task removed — scheduling restart alarm")
            scheduleRestartAlarm(this, RESTART_DELAY_MS)
        }
    }

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacks(heartbeatRunnable)
        stopLocationUpdates()
        releaseWakeLock()
        networkExecutor.shutdownNow()

        if (!explicitStopRequested &&
            !LocationServicePrefs.isExplicitlyStopped(this) &&
            LocationServicePrefs.isEnabled(this) &&
            LocationServicePrefs.getToken(this).isNotEmpty() &&
            hasLocationPermission(this)
        ) {
            Log.d(TAG, "Service destroyed unexpectedly — scheduling restart alarm")
            scheduleRestartAlarm(this, RESTART_DELAY_MS)
        }
        Log.d(TAG, "BackgroundLocationService destroyed")
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun promoteToForeground(): Boolean {
        val notification = buildNotification()
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceCompat.startForeground(
                    this,
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: SecurityException) {
            Log.e(TAG, "SecurityException starting location foreground service", e)
            false
        } catch (e: Exception) {
            Log.e(TAG, "Failed starting foreground service", e)
            false
        }
    }

    private fun stopForegroundCompat() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
    }

    private fun buildNotification(): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val contentIntent = if (launchIntent != null) {
            PendingIntent.getActivity(
                this,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("TrackLovedOnes")
            .setContentText("Live location sharing is active in background")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(contentIntent)
            .build()
    }

    @SuppressLint("MissingPermission")
    private fun startLocationUpdates() {
        if (!hasLocationPermission(this)) return
        if (isRequestingUpdates.getAndSet(true)) return

        try {
            val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, LOCATION_INTERVAL_MS)
                .setMinUpdateIntervalMillis(MIN_INTERVAL_MS)
                .setMinUpdateDistanceMeters(MIN_DISTANCE_METERS.toFloat())
                .build()

            fusedLocationClient.requestLocationUpdates(
                request,
                locationCallback,
                Looper.getMainLooper(),
            )
            Log.d(TAG, "Fused location updates started")
        } catch (e: Exception) {
            isRequestingUpdates.set(false)
            Log.e(TAG, "Error starting fused location updates", e)
        }
    }

    private fun stopLocationUpdates() {
        if (isRequestingUpdates.getAndSet(false)) {
            try {
                fusedLocationClient.removeLocationUpdates(locationCallback)
            } catch (_: Exception) {
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun fetchInitialLocation() {
        if (!hasLocationPermission(this)) return
        try {
            fusedLocationClient.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (loc != null) {
                        lastKnownLat = loc.latitude
                        lastKnownLng = loc.longitude
                        hasLastKnown = true
                        handlePositionUpdate(loc.latitude, loc.longitude, isHeartbeat = false)
                    } else {
                        fallbackLastLocation()
                    }
                }
                .addOnFailureListener {
                    fallbackLastLocation()
                }
        } catch (_: Exception) {
            fallbackLastLocation()
        }
    }

    @SuppressLint("MissingPermission")
    private fun fallbackLastLocation() {
        if (!hasLocationPermission(this)) return
        try {
            fusedLocationClient.lastLocation
                .addOnSuccessListener { loc ->
                    if (loc != null) {
                        lastKnownLat = loc.latitude
                        lastKnownLng = loc.longitude
                        hasLastKnown = true
                        handlePositionUpdate(loc.latitude, loc.longitude, isHeartbeat = true)
                    }
                }
        } catch (_: Exception) {
        }
    }

    private fun scheduleHeartbeatLoop() {
        mainHandler.removeCallbacks(heartbeatRunnable)
        mainHandler.postDelayed(heartbeatRunnable, HEARTBEAT_INTERVAL_MS)
    }

    @SuppressLint("MissingPermission")
    private fun triggerHeartbeat() {
        val lastSentAt = LocationServicePrefs.getLastSentAtMs(this)
        val elapsedMs = System.currentTimeMillis() - lastSentAt
        if (lastSentAt > 0L && elapsedMs < 50_000L) {
            return
        }

        if (hasLastKnown) {
            handlePositionUpdate(lastKnownLat, lastKnownLng, isHeartbeat = true)
        } else if (hasLocationPermission(this)) {
            try {
                fusedLocationClient.lastLocation.addOnSuccessListener { loc ->
                    if (loc != null) {
                        lastKnownLat = loc.latitude
                        lastKnownLng = loc.longitude
                        hasLastKnown = true
                        handlePositionUpdate(loc.latitude, loc.longitude, isHeartbeat = true)
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun handlePositionUpdate(lat: Double, lng: Double, isHeartbeat: Boolean) {
        if (!LocationServicePrefs.isEnabled(this)) return
        val token = LocationServicePrefs.getToken(this)
        if (token.isEmpty()) return

        val now = System.currentTimeMillis()
        val lastSentAt = LocationServicePrefs.getLastSentAtMs(this)
        val hasLast = LocationServicePrefs.hasLastSentLocation(this)

        if (!isHeartbeat && hasLast && lastSentAt > 0L) {
            val elapsed = now - lastSentAt
            val results = FloatArray(1)
            Location.distanceBetween(
                LocationServicePrefs.getLastLat(this),
                LocationServicePrefs.getLastLng(this),
                lat,
                lng,
                results,
            )
            val movedMeters = results[0]
            if (elapsed < HEARTBEAT_INTERVAL_MS &&
                (movedMeters < MIN_DISTANCE_METERS || elapsed < MIN_INTERVAL_MS)
            ) {
                return
            }
        }

        LocationServicePrefs.saveLastSentLocation(this, lat, lng, now)
        val baseUrl = LocationServicePrefs.getBaseUrl(this)
        val sendSos = LocationServicePrefs.isSosActive(this)

        try {
            networkExecutor.execute {
                val userLocStatus = sendUserLocation(baseUrl, token, lat, lng)
                if (userLocStatus == 401) {
                    Log.w(TAG, "Received 401 on location update — stopping background service")
                    explicitStopRequested = true
                    LocationServicePrefs.markExplicitlyStopped(this@BackgroundLocationService)
                    cancelScheduledAlarms(this@BackgroundLocationService)
                    mainHandler.post {
                        stopLocationUpdates()
                        stopForegroundCompat()
                        stopSelf()
                    }
                    return@execute
                }
                if (sendSos) {
                    val sosStatus = sendSosLocation(baseUrl, token, lat, lng)
                    if (sosStatus in 400..499 && sosStatus != 401 && sosStatus != 429) {
                        LocationServicePrefs.clearSosSession(this@BackgroundLocationService)
                    }
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun sendUserLocation(baseUrl: String, token: String, lat: Double, lng: Double): Int {
        return try {
            val payload = JSONObject().apply {
                put("location", JSONObject().apply {
                    put("type", "Point")
                    put("coordinates", JSONArray().apply {
                        put(lng) // Longitude first per GeoJSON
                        put(lat)
                    })
                })
            }.toString()
            executeJsonRequest("$baseUrl/api/v1/auth/userprofile_update", "PATCH", token, payload)
        } catch (e: Exception) {
            Log.e(TAG, "Failed sending user location", e)
            -1
        }
    }

    private fun sendSosLocation(baseUrl: String, token: String, lat: Double, lng: Double): Int {
        return try {
            val payload = JSONObject().apply {
                put("latitude", lat)
                put("longitude", lng)
            }.toString()
            executeJsonRequest("$baseUrl/api/v1/sos/update-location", "POST", token, payload)
        } catch (e: Exception) {
            Log.e(TAG, "Failed sending SOS location", e)
            -1
        }
    }

    private fun executeJsonRequest(
        urlStr: String,
        method: String,
        token: String,
        jsonBody: String,
    ): Int {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = method
                connectTimeout = 10_000
                readTimeout = 10_000
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Authorization", "Bearer $token")
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(jsonBody)
                writer.flush()
            }
            val code = conn.responseCode
            Log.d(TAG, "$method $urlStr -> $code")
            code
        } finally {
            conn?.disconnect()
        }
    }

    @SuppressLint("WakelockTimeout")
    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKELOCK_TAG).apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
            wakeLock = null
        } catch (_: Exception) {
        }
    }

    companion object {
        private const val TAG = "BgLocationService"
        const val CHANNEL_ID = "track_location_service_channel"
        private const val NOTIFICATION_ID = 88421
        private const val WAKELOCK_TAG = "trackLovedOne:BgLocationWakeLock"

        const val ACTION_START = "com.trackLovedOne.action.START_LOCATION_SERVICE"
        const val ACTION_STOP = "com.trackLovedOne.action.STOP_LOCATION_SERVICE"
        const val ACTION_HEARTBEAT = "com.trackLovedOne.action.HEARTBEAT_LOCATION_SERVICE"

        private const val LOCATION_INTERVAL_MS = 5_000L
        private const val MIN_INTERVAL_MS = 3_000L
        private const val MIN_DISTANCE_METERS = 5.0
        private const val HEARTBEAT_INTERVAL_MS = 60_000L
        private const val RESTART_DELAY_MS = 1_500L

        private const val REQ_HEARTBEAT_ALARM = 88422
        private const val REQ_RESTART_ALARM = 88423

        @Volatile
        var isRunning: Boolean = false
            private set

        fun ensureNotificationChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Live Location Tracking",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Keeps live location sharing active even when the app is in background"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                nm.createNotificationChannel(channel)
            }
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

        fun startServiceSafely(context: Context, action: String = ACTION_START): Boolean {
            if (!hasLocationPermission(context)) return false
            return try {
                val intent = Intent(context, BackgroundLocationService::class.java).apply {
                    this.action = action
                }
                ContextCompat.startForegroundService(context, intent)
                true
            } catch (e: Exception) {
                Log.e(TAG, "Unable to start foreground service ($action)", e)
                false
            }
        }

        fun stopService(context: Context) {
            LocationServicePrefs.markExplicitlyStopped(context)
            cancelScheduledAlarms(context)
            try {
                val intent = Intent(context, BackgroundLocationService::class.java).apply {
                    action = ACTION_STOP
                }
                context.stopService(intent)
            } catch (_: Exception) {
            }
        }

        fun scheduleNextAlarmHeartbeat(context: Context) {
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val intent = Intent(context, LocationRestartReceiver::class.java).apply {
                    action = LocationRestartReceiver.ACTION_HEARTBEAT_ALARM
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    REQ_HEARTBEAT_ALARM,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                val triggerAt = SystemClock.elapsedRealtime() + HEARTBEAT_INTERVAL_MS
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
                } else {
                    am.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed scheduling heartbeat alarm", e)
            }
        }

        fun scheduleRestartAlarm(context: Context, delayMs: Long) {
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val intent = Intent(context, LocationRestartReceiver::class.java).apply {
                    action = LocationRestartReceiver.ACTION_RESTART_SERVICE
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    REQ_RESTART_ALARM,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                val triggerAt = SystemClock.elapsedRealtime() + delayMs
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
                } else {
                    am.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed scheduling restart alarm", e)
            }
        }

        fun cancelScheduledAlarms(context: Context) {
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                for ((req, act) in listOf(
                    REQ_HEARTBEAT_ALARM to LocationRestartReceiver.ACTION_HEARTBEAT_ALARM,
                    REQ_RESTART_ALARM to LocationRestartReceiver.ACTION_RESTART_SERVICE,
                )) {
                    val intent = Intent(context, LocationRestartReceiver::class.java).apply {
                        action = act
                    }
                    val pi = PendingIntent.getBroadcast(
                        context,
                        req,
                        intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    am.cancel(pi)
                }
            } catch (_: Exception) {
            }
        }
    }
}
