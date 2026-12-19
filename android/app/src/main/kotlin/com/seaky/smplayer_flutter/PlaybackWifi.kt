package com.seaky.smplayer_flutter

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

class PlaybackWifi : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private var lock: WifiManager.WifiLock? = null

    @Suppress("DEPRECATION")
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val wifi = binding.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager?
        channel = MethodChannel(binding.binaryMessenger, "smplayer_flutter/playback_wifi")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "setActive") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (call.arguments == true && lock == null) {
                lock = wifi?.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "SMPlayer:RemotePlayback")
                    ?.apply { acquire() }
            } else if (call.arguments == false) {
                release()
            }
            result.success(null)
        }
    }

    private fun release() {
        lock?.release()
        lock = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        release()
    }
}
