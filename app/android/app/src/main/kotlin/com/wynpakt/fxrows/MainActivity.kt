package com.wynpakt.fxrows

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.wynpakt.fxrows/network_country",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getNetworkCountryIso") {
                result.success(networkCountryIso())
            } else {
                result.notImplemented()
            }
        }
    }

    /// Lowercase ISO country of the registered mobile network, or empty.
    ///
    /// [TelephonyManager.getNetworkCountryIso] is the MCC of the current
    /// operator or a nearby cell. It is not GPS. Devices without a cellular
    /// radio throw; those return empty so the app simply skips auto-show.
    private fun networkCountryIso(): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY_RADIO_ACCESS)
        ) {
            return ""
        }
        val telephony = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            ?: return ""
        return try {
            telephony.networkCountryIso?.trim()?.lowercase().orEmpty()
        } catch (_: RuntimeException) {
            ""
        }
    }
}
