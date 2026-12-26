// Drop this MethodChannel inside your Android MainActivity.kt to unlock
// Android X-axis linear motor fine haptics (CLOCK_TICK / TEXT_HANDLE_MOVE /
// CONTEXT_CLICK / CONFIRM / GESTURE_THRESHOLD_ACTIVATE / REJECT).
//
// If omitted (or on iOS / Web / HarmonyOS), MochiFineHaptics gracefully falls
// back to Flutter's built-in HapticFeedback with zero crash.

import android.os.Build
import android.view.HapticFeedbackConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.ghn.ui/haptics"
        ).setMethodCallHandler { call, result ->
            val view = window?.decorView
            if (view == null) {
                result.success(false)
                return@setMethodCallHandler
            }
            val constant = when (call.method) {
                "tick" -> HapticFeedbackConstants.CLOCK_TICK
                "softTick" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                    HapticFeedbackConstants.TEXT_HANDLE_MOVE
                } else {
                    HapticFeedbackConstants.CLOCK_TICK
                }
                "contextClick" -> HapticFeedbackConstants.CONTEXT_CLICK
                "confirm" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    HapticFeedbackConstants.CONFIRM
                } else {
                    HapticFeedbackConstants.CONTEXT_CLICK
                }
                "threshold" -> if (Build.VERSION.SDK_INT >= 34) {
                    HapticFeedbackConstants.GESTURE_THRESHOLD_ACTIVATE
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    HapticFeedbackConstants.CONFIRM
                } else {
                    HapticFeedbackConstants.CONTEXT_CLICK
                }
                "reject" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    HapticFeedbackConstants.REJECT
                } else {
                    HapticFeedbackConstants.LONG_PRESS
                }
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            result.success(view.performHapticFeedback(constant))
        }
    }
}
