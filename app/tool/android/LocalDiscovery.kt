package com.ruhulaminrevens.netcare_pro

import android.Manifest
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper

@Suppress("DEPRECATION")
internal class LocalDiscovery(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private val entries = linkedMapOf<String, Map<String, Any?>>()
    private val stopActions = mutableListOf<() -> Unit>()
    private val deadline = Runnable { finish("devicesFinished") }
    private var result: ((Map<String, Any?>) -> Unit)? = null

    fun start(bluetooth: Boolean, reply: (Map<String, Any?>) -> Unit) {
        finish("devicesStopped")
        entries.clear()
        result = reply
        if (bluetooth) startBluetooth() else startLan()
        if (result != null) handler.postDelayed(deadline, 8000)
    }

    private fun granted(name: String) =
        context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED

    private fun startBluetooth() {
        if (Build.VERSION.SDK_INT >= 31) {
            if (!granted(Manifest.permission.BLUETOOTH_SCAN) ||
                !granted(Manifest.permission.BLUETOOTH_CONNECT)) {
                finish("devicePermissionRequired")
                return
            }
        } else if (!granted(Manifest.permission.ACCESS_FINE_LOCATION)) {
            finish("devicePermissionRequired")
            return
        }
        val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
        val scanner = adapter?.bluetoothLeScanner
        if (scanner == null) {
            finish("bluetoothUnavailable")
            return
        }
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, sample: ScanResult) {
                handler.post {
                    if (result == null || !stopActions.contains(stopAction)) return@post
                    val address = runCatching { sample.device.address }.getOrNull() ?: return@post
                    record(
                        address,
                        mapOf(
                            "name" to sample.scanRecord?.deviceName?.take(120),
                            "detail" to address,
                            "rssi" to sample.rssi,
                        ),
                    )
                }
            }

            val stopAction: () -> Unit = { scanner.stopScan(this) }

            override fun onScanFailed(errorCode: Int) {
                handler.post {
                    if (stopActions.contains(stopAction)) finish("deviceScanFailed")
                }
            }
        }
        stopActions.add(callback.stopAction)
        if (runCatching { scanner.startScan(callback) }.isFailure) {
            finish("deviceScanFailed")
        }
    }

    private fun startLan() {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        val network = connectivity?.activeNetwork
        val caps = network?.let { connectivity?.getNetworkCapabilities(it) }
        if (network == null || caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) != true ||
            caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true) {
            finish("localWifiRequired")
            return
        }
        val manager = context.getSystemService(NsdManager::class.java)
        if (manager == null) {
            finish("deviceScanFailed")
            return
        }
        for (type in listOf("_http._tcp.", "_ipp._tcp.", "_airplay._tcp.", "_googlecast._tcp.")) {
            val listener = object : NsdManager.DiscoveryListener {
                val stopAction: () -> Unit = { manager.stopServiceDiscovery(this) }
                override fun onDiscoveryStarted(serviceType: String) = Unit
                override fun onDiscoveryStopped(serviceType: String) = Unit
                override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit
                override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                    handler.post {
                        if (stopActions.remove(stopAction) && stopActions.isEmpty()) {
                            finish("deviceScanFailed")
                        }
                    }
                }

                override fun onServiceFound(info: NsdServiceInfo) {
                    handler.post {
                        if (result != null && stopActions.contains(stopAction)) {
                            record(
                                type + info.serviceName,
                                mapOf("name" to info.serviceName.take(120), "detail" to type),
                            )
                        }
                    }
                }

                override fun onServiceLost(info: NsdServiceInfo) {
                    handler.post {
                        if (stopActions.contains(stopAction)) entries.remove(type + info.serviceName)
                    }
                }
            }
            stopActions.add(listener.stopAction)
            if (runCatching {
                if (Build.VERSION.SDK_INT >= 33) {
                    manager.discoverServices(
                        type, NsdManager.PROTOCOL_DNS_SD, network, context.mainExecutor, listener,
                    )
                } else {
                    manager.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, listener)
                }
            }.isFailure) {
                stopActions.remove(listener.stopAction)
            }
        }
        if (stopActions.isEmpty()) finish("deviceScanFailed")
    }

    private fun record(key: String, data: Map<String, Any?>) {
        if (entries.size < 80 || entries.containsKey(key)) entries[key] = data
    }

    fun finish(state: String = "devicesStopped") {
        val callback = result ?: return
        result = null
        handler.removeCallbacks(deadline)
        for (stop in stopActions) runCatching { stop() }
        stopActions.clear()
        callback(mapOf("state" to state, "entries" to entries.values.toList()))
    }
}
