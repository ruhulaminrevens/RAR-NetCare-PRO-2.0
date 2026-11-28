package com.ruhulaminrevens.netcare_pro

import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.ruhulaminrevens.netcare_pro/network"
        ).setMethodCallHandler { call, result ->
            if (call.method != "isVpnActive") {
                result.notImplemented()
            } else {
                val connectivity = getSystemService(ConnectivityManager::class.java)
                val network = connectivity?.activeNetwork
                val capabilities = network?.let { connectivity?.getNetworkCapabilities(it) }
                result.success(capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_VPN))
            }
        }
    }
}
