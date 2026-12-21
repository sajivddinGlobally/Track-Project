package com.trackLovedOne

import android.content.Context
import android.content.SharedPreferences

object LocationServicePrefs {
    private const val PREFS_NAME = "track_loved_bg_location"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_TOKEN = "auth_token"
    private const val KEY_BASE_URL = "api_base_url"
    private const val KEY_SOS_STARTED_AT_MS = "sos_started_at_ms"
    private const val KEY_SOS_WINDOW_MS = "sos_window_ms"
    private const val KEY_LAST_LAT = "last_lat"
    private const val KEY_LAST_LNG = "last_lng"
    private const val KEY_HAS_LAST_LOC = "has_last_loc"
    private const val KEY_LAST_SENT_AT_MS = "last_sent_at_ms"
    private const val KEY_EXPLICIT_STOP = "explicit_stop"

    const val DEFAULT_BASE_URL = "https://api.tracklovedones.com"
    const val DEFAULT_SOS_WINDOW_MS = 2L * 60L * 60L * 1000L // 2 hours

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveStartConfig(
        context: Context,
        token: String,
        baseUrl: String?,
        sosStartedAtMs: Long,
        sosWindowMs: Long,
    ) {
        val cleanBase = baseUrl?.trim()?.trimEnd('/').takeUnless { it.isNullOrEmpty() }
            ?: DEFAULT_BASE_URL
        prefs(context).edit()
            .putBoolean(KEY_ENABLED, true)
            .putBoolean(KEY_EXPLICIT_STOP, false)
            .putString(KEY_TOKEN, token)
            .putString(KEY_BASE_URL, cleanBase)
            .putLong(KEY_SOS_STARTED_AT_MS, sosStartedAtMs)
            .putLong(KEY_SOS_WINDOW_MS, if (sosWindowMs > 0L) sosWindowMs else DEFAULT_SOS_WINDOW_MS)
            .apply()
    }

    fun updateToken(context: Context, token: String) {
        prefs(context).edit()
            .putString(KEY_TOKEN, token)
            .apply()
    }

    fun updateSosSession(context: Context, startedAtMs: Long, windowMs: Long) {
        prefs(context).edit()
            .putLong(KEY_SOS_STARTED_AT_MS, startedAtMs)
            .putLong(KEY_SOS_WINDOW_MS, if (windowMs > 0L) windowMs else DEFAULT_SOS_WINDOW_MS)
            .apply()
    }

    fun clearSosSession(context: Context) {
        prefs(context).edit()
            .putLong(KEY_SOS_STARTED_AT_MS, 0L)
            .apply()
    }

    fun markExplicitlyStopped(context: Context) {
        prefs(context).edit()
            .putBoolean(KEY_ENABLED, false)
            .putBoolean(KEY_EXPLICIT_STOP, true)
            .remove(KEY_TOKEN)
            .putLong(KEY_SOS_STARTED_AT_MS, 0L)
            .putBoolean(KEY_HAS_LAST_LOC, false)
            .putLong(KEY_LAST_SENT_AT_MS, 0L)
            .apply()
    }

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, false)

    fun isExplicitlyStopped(context: Context): Boolean =
        prefs(context).getBoolean(KEY_EXPLICIT_STOP, false)

    fun getToken(context: Context): String =
        prefs(context).getString(KEY_TOKEN, "") ?: ""

    fun getBaseUrl(context: Context): String =
        prefs(context).getString(KEY_BASE_URL, DEFAULT_BASE_URL)?.trimEnd('/')
            ?: DEFAULT_BASE_URL

    fun isSosActive(context: Context): Boolean {
        val p = prefs(context)
        val startedAt = p.getLong(KEY_SOS_STARTED_AT_MS, 0L)
        if (startedAt <= 0L) return false
        val windowMs = p.getLong(KEY_SOS_WINDOW_MS, DEFAULT_SOS_WINDOW_MS)
        if (System.currentTimeMillis() - startedAt > windowMs) {
            clearSosSession(context)
            return false
        }
        return true
    }

    fun saveLastSentLocation(context: Context, lat: Double, lng: Double, timestampMs: Long) {
        prefs(context).edit()
            .putBoolean(KEY_HAS_LAST_LOC, true)
            .putLong(KEY_LAST_LAT, java.lang.Double.doubleToRawLongBits(lat))
            .putLong(KEY_LAST_LNG, java.lang.Double.doubleToRawLongBits(lng))
            .putLong(KEY_LAST_SENT_AT_MS, timestampMs)
            .apply()
    }

    fun hasLastSentLocation(context: Context): Boolean =
        prefs(context).getBoolean(KEY_HAS_LAST_LOC, false)

    fun getLastLat(context: Context): Double =
        java.lang.Double.longBitsToDouble(prefs(context).getLong(KEY_LAST_LAT, 0L))

    fun getLastLng(context: Context): Double =
        java.lang.Double.longBitsToDouble(prefs(context).getLong(KEY_LAST_LNG, 0L))

    fun getLastSentAtMs(context: Context): Long =
        prefs(context).getLong(KEY_LAST_SENT_AT_MS, 0L)
}
