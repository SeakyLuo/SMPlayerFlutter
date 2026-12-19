package com.seaky.smplayer_flutter

import android.media.audiofx.AudioEffect
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.EnvironmentalReverb
import android.os.Build
import kotlin.math.log10
import kotlin.math.roundToInt
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/** The effect belongs to the playback engine, never the system output mix. */
class PlaybackEqualizer : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private var processor: Processor? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "smplayer_flutter/equalizer")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "apply") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val gains = call.argument<List<Int>>("gains")
            val session = call.argument<Int>("session")
            try {
                if (processor?.session != session || gains == null) release()
                if (gains != null && session != null) {
                    require(session > 0 && Build.VERSION.SDK_INT >= 28)
                    if (processor == null) processor = Processor(session)
                    result.success(processor!!.apply(gains))
                    return@setMethodCallHandler
                }
                result.success(null)
            } catch (error: RuntimeException) {
                release()
                result.error("equalizer_unavailable", error.message, null)
            }
        }
    }

    private fun release() {
        processor?.release()
        processor = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        release()
    }

    @android.annotation.TargetApi(28)
    private class Processor(val session: Int) {
        // DynamicsProcessing takes upper band edges, not center frequencies.
        private val edges = floatArrayOf(45f, 89f, 177f, 354f, 707f, 1414f, 2828f, 5657f, 11314f, 20000f)
        private val config = DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION, 2,
            true, edges.size, false, 0, false, 0, false
        ).build()
        val effect = DynamicsProcessing(0, session, config)
        private var previous: List<Int>? = null

        private var room: EnvironmentalReverb? = null
        private var roomUnsupported = false

        fun release() {
            room?.release()
            effect.release()
        }

        private fun applyRoom(amount: Int, decay: Int): Boolean {
            if (amount == 0) {
                room?.release()
                room = null
                return true
            }
            if (roomUnsupported) return false
            try {
                // Only use an insert on this player's session, never the global mix.
                val reverb = room ?: EnvironmentalReverb(0, session).also { room = it }
                check(reverb.descriptor.connectMode == AudioEffect.EFFECT_INSERT)
                if (previous?.get(12) != decay || previous?.get(11) == 0) {
                    reverb.decayTime = decay
                }
                if (previous?.get(11) != amount) {
                    reverb.roomLevel = (2000 * log10(amount / 100.0)).roundToInt().toShort()
                }
                if (previous == null || previous?.get(11) == 0) {
                    reverb.reverbLevel = -600
                    check(reverb.setEnabled(true) == AudioEffect.SUCCESS)
                }
                return true
            } catch (error: RuntimeException) {
                room?.release()
                room = null
                roomUnsupported = true
                return false
            }
        }

        fun apply(gains: List<Int>): Boolean {
            if (previous?.first() != gains.first()) effect.setInputGainAllChannelsTo(gains.first().toFloat())
            edges.forEachIndexed { index, edge ->
                val gain = gains[index + 1]
                if (previous?.get(index + 1) != gain) {
                    effect.setPreEqBandAllChannelsTo(index, DynamicsProcessing.EqBand(true, edge, gain.toFloat()))
                }
            }
            if (previous == null) check(effect.setEnabled(true) == AudioEffect.SUCCESS)
            val applied = applyRoom(gains[11], gains[12])
            previous = gains
            return applied
        }
    }
}
