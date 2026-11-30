package com.omnimouse

import android.app.Activity
import android.app.AlertDialog
import android.os.Bundle
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.Gravity
import android.graphics.Color
import android.graphics.Typeface
import android.widget.*

class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var log: TextView
    private lateinit var mapList: LinearLayout
    private val mappings = linkedMapOf("W" to "تحرك للأمام", "A" to "تحرك لليسار", "S" to "تحرك للخلف", "D" to "تحرك لليمين", "SPACE" to "قفز", "R" to "إعادة التلقيم", "F" to "تفاعل", "SHIFT" to "انحناء / جري")

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.rgb(10, 13, 20)
        window.navigationBarColor = Color.rgb(10, 13, 20)
        buildUi()
        loadProfile()
        refreshMappings()
    }

    private fun buildUi() {
        val root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(22, 28, 22, 20); setBackgroundColor(Color.rgb(10,13,20)) }
        fun label(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
            text = value; textSize = size; setTextColor(color); if (bold) setTypeface(null, Typeface.BOLD); setPadding(0, 8, 0, 8)
        }
        root.addView(label("OMNI  MOUSE", 28f, Color.rgb(236,185,75), true))
        root.addView(label("PRO GAMING INPUT STUDIO  •  ANDROID 16", 11f, Color.LTGRAY))
        status = label("افحص توصيل الماوس والكيبورد", 15f, Color.rgb(125,220,170), true)
        root.addView(status)
        root.addView(Button(this).apply { text = "اختبار الأجهزة المتصلة"; setOnClickListener { updateStatus() } })
        root.addView(label("ملفات التحكم", 20f, Color.WHITE, true))
        root.addView(label("تخطيط PUBG MOBILE — قابل للتعديل", 13f, Color.LTGRAY))
        mapList = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(ScrollView(this).apply { addView(mapList) }, LinearLayout.LayoutParams(-1, 0, 1f))
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        row.addView(Button(this).apply { text = "إضافة زر"; setOnClickListener { addMapping() } }, LinearLayout.LayoutParams(0, -2, 1f))
        row.addView(Button(this).apply { text = "حفظ"; setOnClickListener { saveProfile(); Toast.makeText(this@MainActivity, "تم حفظ التخطيط", Toast.LENGTH_SHORT).show() } }, LinearLayout.LayoutParams(0, -2, 1f))
        root.addView(row)
        log = label("اختبار الإدخال: حرّك الماوس أو اضغط أي زر بالكيبورد.", 12f, Color.LTGRAY)
        root.addView(log)
        setContentView(root)
    }

    private fun updateStatus() {
        val devices: List<InputDevice> = InputDevice.getDeviceIds().map { deviceId -> InputDevice.getDevice(deviceId) }.filterNotNull()
        val mouse = devices.any { it.supportsSource(InputDevice.SOURCE_MOUSE) || it.supportsSource(InputDevice.SOURCE_TOUCHPAD) }
        val keyboard = devices.any { it.supportsSource(InputDevice.SOURCE_KEYBOARD) }
        status.text = "الماوس: " + (if (mouse) "متصل" else "غير مكتشف") + "   |   الكيبورد: " + (if (keyboard) "متصل" else "غير مكتشف")
        log.text = devices.joinToString("\n") { "• " + it.name }.ifBlank { "لم يتم اكتشاف أجهزة إدخال خارجية." }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            val name = KeyEvent.keyCodeToString(event.keyCode).removePrefix("KEYCODE_")
            log.text = "آخر زر: " + name
            status.text = "تم استقبال إدخال من الكيبورد"
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.source and InputDevice.SOURCE_MOUSE == InputDevice.SOURCE_MOUSE) {
            log.text = "الماوس يعمل • X: " + event.x.toInt() + " Y: " + event.y.toInt()
            status.text = "تم استقبال حركة الماوس"
        }
        return super.onGenericMotionEvent(event)
    }

    private fun refreshMappings() {
        mapList.removeAllViews()
        mappings.forEach { (key, action) ->
            val line = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL; setPadding(0, 4, 0, 4) }
            line.addView(TextView(this).apply { text = key; textSize = 14f; setTextColor(Color.rgb(236,185,75)); setTypeface(null, Typeface.BOLD) }, LinearLayout.LayoutParams(90, -2))
            line.addView(TextView(this).apply { text = action; textSize = 14f; setTextColor(Color.WHITE) }, LinearLayout.LayoutParams(0, -2, 1f))
            line.addView(Button(this).apply { text = "تعديل"; setOnClickListener { editMapping(key, action) } })
            mapList.addView(line)
        }
    }

    private fun editMapping(key: String, old: String) {
        val input = EditText(this).apply { setText(old) }
        AlertDialog.Builder(this).setTitle("تعديل وظيفة " + key).setView(input)
            .setPositiveButton("حفظ") { _, _ -> mappings[key] = input.text.toString(); refreshMappings() }
            .setNegativeButton("إلغاء", null).show()
    }

    private fun addMapping() {
        val input = EditText(this).apply { hint = "مثال: Q" }
        AlertDialog.Builder(this).setTitle("اسم الزر الجديد").setView(input)
            .setPositiveButton("إضافة") { _, _ -> val key = input.text.toString().uppercase(); if (key.isNotBlank()) { mappings[key] = "وظيفة جديدة"; refreshMappings() } }
            .setNegativeButton("إلغاء", null).show()
    }

    private fun saveProfile() {
        val data = mappings.entries.joinToString("\n") { it.key + "|" + it.value }
        getSharedPreferences("profiles", MODE_PRIVATE).edit().putString("pubg", data).apply()
    }

    private fun loadProfile() {
        val data = getSharedPreferences("profiles", MODE_PRIVATE).getString("pubg", null) ?: return
        mappings.clear()
        data.lines().forEach { val parts = it.split("|", limit = 2); if (parts.size == 2) mappings[parts[0]] = parts[1] }
    }
}
