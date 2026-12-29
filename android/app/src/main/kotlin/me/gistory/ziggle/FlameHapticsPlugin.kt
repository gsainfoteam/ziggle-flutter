package me.gistory.ziggle

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Plays an animated flame-ignition haptic pattern synchronized to
 * `flame.lottie` on the `ziggle/haptics` channel.
 *
 * Uses `VibrationEffect.Composition` on API 30+ when all required primitives
 * are supported, falls back to `VibrationEffect.createWaveform` when amplitude
 * control is available, and otherwise returns `false` so Dart falls back to
 * `HapticFeedback.mediumImpact()`.
 */
class FlameHapticsPlugin private constructor(
    private val context: Context,
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL = "ziggle/haptics"

        // Waveform fallback aligned to 0ms press, 90..280ms rise, 283ms peak,
        // 342ms spark 1, and 433ms spark 2.
        private val WAVEFORM_TIMINGS = longArrayOf(
            20L, 70L, 65L, 65L, 60L, 25L, 35L, 20L, 65L, 20L,
        )
        private val WAVEFORM_AMPLITUDES = intArrayOf(
            115, 0, 45, 95, 155, 255, 60, 105, 35, 72,
        )

        fun register(context: Context, messenger: BinaryMessenger) {
            MethodChannel(messenger, CHANNEL).setMethodCallHandler(
                FlameHapticsPlugin(context.applicationContext),
            )
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prepareFlame" -> result.success(null)
            "playFlame" -> result.success(playFlame())
            "stopFlame" -> {
                stopFlame()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun getVibrator(): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }

    private fun stopFlame() {
        try {
            getVibrator()?.cancel()
        } catch (_: Throwable) {
            // Ignore cancellation errors on restricted devices.
        }
    }

    private fun playFlame(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val vibrator = getVibrator() ?: return false
        if (!vibrator.hasVibrator()) return false

        try {
            vibrator.cancel()

            // Respect the system touch-feedback toggle on API 26-32; API 33+
            // enforces it automatically via VibrationAttributes.USAGE_TOUCH.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
                !isTouchHapticsEnabled()
            ) {
                return true
            }

            val effect = buildEffect(vibrator) ?: return false

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_TOUCH)
                    .build()
                vibrator.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                val audioAttrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, audioAttrs)
            }
            return true
        } catch (_: Throwable) {
            return false
        }
    }

    private fun isTouchHapticsEnabled(): Boolean =
        try {
            Settings.System.getInt(
                context.contentResolver,
                Settings.System.HAPTIC_FEEDBACK_ENABLED,
                1,
            ) != 0
        } catch (_: Throwable) {
            true
        }

    private fun buildEffect(vibrator: Vibrator): VibrationEffect? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            vibrator.areAllPrimitivesSupported(
                VibrationEffect.Composition.PRIMITIVE_TICK,
                VibrationEffect.Composition.PRIMITIVE_QUICK_RISE,
                VibrationEffect.Composition.PRIMITIVE_CLICK,
            )
        ) {
            return VibrationEffect.startComposition()
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.45f, 0)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_QUICK_RISE, 0.6f, 78)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_CLICK, 1.0f, 20)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.4f, 45)
                .addPrimitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.28f, 75)
                .compose()
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            vibrator.hasAmplitudeControl()
        ) {
            return VibrationEffect.createWaveform(
                WAVEFORM_TIMINGS,
                WAVEFORM_AMPLITUDES,
                -1,
            )
        }

        return null
    }
}
