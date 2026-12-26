package com.hub.game_hub

import android.content.Intent
import android.content.IntentFilter
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hub").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> {
                    val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    result.success(packageManager.queryIntentActivities(main, 0).map {
                        mapOf("name" to it.loadLabel(packageManager).toString(), "pkg" to it.activityInfo.packageName)
                    })
                }
                "launch" -> {
                    val i = packageManager.getLaunchIntentForPackage(call.arguments as String)
                    if (i != null) startActivity(i)
                    result.success(i != null)
                }
                "temp" -> {
                    val b = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                    result.success((b?.getIntExtra("temperature", 0) ?: 0) / 10.0)
                }
                "settings" -> {
                    try { startActivity(Intent(call.arguments as String)); result.success(true) }
                    catch (e: Exception) { result.success(false) }
                }
                else -> result.notImplemented()
            }
        }
    }
}
