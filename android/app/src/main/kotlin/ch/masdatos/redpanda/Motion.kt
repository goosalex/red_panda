package ch.masdatos.redpanda

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.EventChannel
import kotlin.math.atan2

/**
 * EventChannel `red_panda/motion` (lib/platform/motion.dart), the twin of
 * ios/Runner/Motion.swift: while Dart listens, emits [x, y] at ~30 Hz from gravity,
 * smoothed, each in -1..1.
 *  x: roll, side to side (-1 tipped fully left, +1 fully right).
 *  y: pitch around a natural ~45° reading angle (+1 upright, -1 lying flat face up).
 * Android sensors report the reaction to gravity (flat face up: z = +9.81), iOS the
 * gravity direction in g (z = -1), so values are negated and divided by g.
 */
class MotionStreamHandler(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var events: EventChannel.EventSink? = null
    private var smoothed: Pair<Double, Double>? = null

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        stop()
        events = sink
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_GRAVITY)
            ?: sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) // low-pass removes most shake
            ?: return
        sensors.registerListener(this, sensor, 33_333) // ~30 Hz, in microseconds
    }

    override fun onCancel(arguments: Any?) = stop()

    private fun stop() {
        sensors.unregisterListener(this)
        events = null
        smoothed = null
    }

    override fun onSensorChanged(e: SensorEvent) {
        val g = SensorManager.GRAVITY_EARTH.toDouble()
        val gx = -e.values[0] / g
        val gy = -e.values[1] / g
        val gz = -e.values[2] / g
        val x = clamp(gx)
        // 0° flat face up, 90° upright; 45° maps to 0.
        val pitch = atan2(-gy, -gz)
        val y = clamp((pitch - Math.PI / 4) / (Math.PI / 4))
        val s = smoothed?.let { (px, py) -> Pair(px + ALPHA * (x - px), py + ALPHA * (y - py)) } ?: Pair(x, y)
        smoothed = s
        events?.success(listOf(s.first, s.second))
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun clamp(v: Double) = if (v.isFinite()) v.coerceIn(-1.0, 1.0) else 0.0

    private companion object {
        const val ALPHA = 0.25 // low-pass factor per sample
    }
}
