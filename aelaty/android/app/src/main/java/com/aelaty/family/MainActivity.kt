package com.aelaty.family

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Build
import android.widget.*
import android.graphics.Color
import android.view.Gravity
import android.view.ViewGroup

class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var coords: TextView
    private val req = 41

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(28, 36, 28, 36)
            setBackgroundColor(Color.rgb(12, 20, 30))
        }
        fun label(text: String, size: Float, color: Int = Color.WHITE) =
            TextView(this).apply { this.text=text; textSize=size; setTextColor(color); gravity=Gravity.CENTER; setPadding(8,14,8,14) }
        root.addView(label("عائلتي", 34f, Color.rgb(231,190,95)))
        root.addView(label("مشاركة الموقع العائلية", 18f))
        root.addView(label("المشاركة واضحة وبموافقة صاحبة الجهاز، ويمكن إيقافها في أي وقت.", 14f, Color.LTGRAY))
        status = label("الموقع غير مُشارك", 18f, Color.rgb(255,190,90))
        root.addView(status)
        coords = label("لم يتم تحديد الموقع بعد", 15f, Color.LTGRAY)
        root.addView(coords)
        val start = Button(this).apply { text="بدء مشاركة موقعي" }
        root.addView(start, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        val stop = Button(this).apply { text="إيقاف المشاركة" }
        root.addView(stop, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        root.addView(label("تنبيه: هذا الإصدار الأولي يعرض موقع هذا الجهاز فقط. ربط جهاز ولي الأمر وجهاز الابنة بخدمة آمنة لم يُفعّل بعد.", 13f, Color.LTGRAY))
        setContentView(root)
        start.setOnClickListener { beginShare() }
        stop.setOnClickListener { stopService(Intent(this, LocationShareService::class.java)); refresh() }
        refresh()
    }

    private fun beginShare() {
        val permissions = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        if (Build.VERSION.SDK_INT >= 33) permissions.add(Manifest.permission.POST_NOTIFICATIONS)
        val missing = permissions.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isNotEmpty()) { requestPermissions(missing.toTypedArray(), req); return }
        startForegroundService(Intent(this, LocationShareService::class.java))
        status.text = "جاري مشاركة موقع هذا الجهاز"
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == req && results.isNotEmpty() && results.any { it == PackageManager.PERMISSION_GRANTED }) beginShare()
        else status.text = "يلزم السماح بإذن الموقع لبدء المشاركة"
    }

    private fun refresh() {
        val p = getSharedPreferences("aelaty_location", MODE_PRIVATE)
        val active = p.getBoolean("active", false)
        status.text = if (active) "مشاركة الموقع مفعّلة" else "الموقع غير مُشارك"
        val lat = p.getString("lat", null); val lon = p.getString("lon", null)
        coords.text = if (lat != null && lon != null) "خط العرض: $lat\nخط الطول: $lon" else "لم يتم تحديد الموقع بعد"
    }

    override fun onResume() { super.onResume(); refresh() }
}