package com.variantconst.marchkov_helper

import android.graphics.Rect
import android.os.Build
import android.view.View
import android.view.autofill.AutofillManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "marchkov/autofill")
            .setMethodCallHandler { call, result ->
                if (call.method != "request") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val id = call.argument<String>("id")
                val bounds = call.argument<List<Int>>("bounds")
                val view = findViewById<View>(FLUTTER_VIEW_ID)
                if (Build.VERSION.SDK_INT < 26 || view == null || id == null ||
                    bounds == null || bounds.size != 4) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val manager = getSystemService(AutofillManager::class.java)
                if (manager == null || !manager.isEnabled) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val origin = IntArray(2)
                view.getLocationOnScreen(origin)
                val rect = Rect(bounds[0], bounds[1], bounds[2], bounds[3])
                rect.offset(origin[0], origin[1])
                // Flutter 3.27 TextInputPlugin uses the Java string hash as the virtual view ID.
                manager.requestAutofill(view, id.hashCode(), rect)
                result.success(true)
            }
    }
}
