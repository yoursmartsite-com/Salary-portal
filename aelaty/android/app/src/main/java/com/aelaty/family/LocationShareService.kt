package com.aelaty.family

import android.app.*
import android.content.Context
import android.content.Intent
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.content.pm.ServiceInfo

class LocationShareService : Service(), LocationListener {
    private lateinit var manager: LocationManager
    private val channel = "aelaty_location_share"

    override fun onCreate() {
        super.onCreate()
        createChannel()
        val notification = Notification.Builder(this, channel)
            .setContentTitle("عائلتي: مشاركة الموقع")
            .setContentText("مشاركة موقع هذا الجهاز مفعّلة ويمكن إيقافها من التطبيق.")
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 29)
            startForeground(7, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        else startForeground(7, notification)
        getSharedPreferences("aelaty_location", Context.MODE_PRIVATE).edit().putBoolean("active", true).apply()
        manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        try {
            if (checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED ||
                checkSelfPermission(android.Manifest.permission.ACCESS_COARSE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED) {
                manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 10000L, 10f, this, Looper.getMainLooper())
                manager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 15000L, 20f, this, Looper.getMainLooper())
                manager.getLastKnownLocation(LocationManager.GPS_PROVIDER)?.let { onLocationChanged(it) }
            }
        } catch (_: Exception) { stopSelf() }
    }

    override fun onLocationChanged(location: Location) {
        getSharedPreferences("aelaty_location", Context.MODE_PRIVATE).edit()
            .putString("lat", location.latitude.toString())
            .putString("lon", location.longitude.toString())
            .putLong("updated", System.currentTimeMillis()).apply()
    }

    override fun onDestroy() {
        try { manager.removeUpdates(this) } catch (_: Exception) {}
        getSharedPreferences("aelaty_location", Context.MODE_PRIVATE).edit().putBoolean("active", false).apply()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            val c = NotificationChannel(channel, "مشاركة الموقع", NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java).createNotificationChannel(c)
        }
    }
}