package com.ruhulaminrevens.netcare_pro

import android.Manifest
import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.ScanResult
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.telephony.CellInfo
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager

@Suppress("DEPRECATION")
internal class RadioDiagnostics(private val context: Context) {
    private val wifi = context.applicationContext.getSystemService(WifiManager::class.java)
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val telephony = context.getSystemService(TelephonyManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val scanTimeout = Runnable { finishScan(false) }
    private var scanCallback: ((Map<String, Any?>) -> Unit)? = null
    private var scanStartedUs = 0L

    private val scanReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != WifiManager.SCAN_RESULTS_AVAILABLE_ACTION) return
            if (!intent.getBooleanExtra(WifiManager.EXTRA_RESULTS_UPDATED, false)) return
            if (readScan().any { it.timestamp >= scanStartedUs }) finishScan(true)
        }
    }

    private fun granted(permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun locationEnabled(): Boolean {
        if (Build.VERSION.SDK_INT >= 28) {
            return context.getSystemService(LocationManager::class.java)?.isLocationEnabled == true
        }
        return Settings.Secure.getInt(
            context.contentResolver, Settings.Secure.LOCATION_MODE, 0,
        ) != 0
    }

    private fun transport(caps: NetworkCapabilities?): String = when {
        caps == null -> "noConnection"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobileData"
        caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
        else -> "otherConnection"
    }

    fun monitorSample(): Map<String, Any?> {
        val network = connectivity?.activeNetwork
        val route = transport(network?.let { connectivity?.getNetworkCapabilities(it) })
        val isLocal = route == "wifi" || route == "ethernet"
        val link = network?.takeIf { isLocal }?.let { connectivity?.getLinkProperties(it) }
        val info = if (route == "wifi") connectedWifi() else null
        val memory = context.getSystemService(ActivityManager::class.java)?.let { manager ->
            ActivityManager.MemoryInfo().also { manager.getMemoryInfo(it) }
        }
        return mapOf(
            "route" to route,
            "handle" to network?.networkHandle,
            "gateway" to link?.routes?.firstOrNull {
                it.isDefaultRoute && it.hasGateway() && it.gateway is java.net.Inet4Address
            }?.gateway?.hostAddress,
            "wifiRssi" to info?.rssi?.takeIf { it in -126..0 },
            "linkMbps" to info?.linkSpeed?.takeIf { it > 0 },
            "availableRamMb" to memory?.availMem?.div(1024 * 1024),
            "lowMemory" to memory?.lowMemory,
            "freeStorageMb" to runCatching {
                android.os.StatFs(context.filesDir.absolutePath).availableBytes / (1024 * 1024)
            }.getOrNull(),
        )
    }

    fun snapshot(): Map<String, Any?> {
        val location = granted(Manifest.permission.ACCESS_FINE_LOCATION)
        val locationOn = locationEnabled()
        val phonePermission = granted(Manifest.permission.READ_PHONE_STATE)
        val network = connectivity?.activeNetwork
        val caps = network?.let { connectivity?.getNetworkCapabilities(it) }
        val link = network?.let { connectivity?.getLinkProperties(it) }
        val transport = caps?.let(::transport)
        val wifiInfo = connectedWifi()

        val hasRadio = telephony != null &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)
        val dataSim = if (hasRadio) SubscriptionManager.getDefaultDataSubscriptionId() else -1
        val dataPhone = telephony?.takeIf { hasRadio }?.let {
            if (dataSim >= 0) it.createForSubscriptionId(dataSim) else it
        }
        return mapOf(
            "location" to location,
            "locationOn" to locationOn,
            "phonePermission" to phonePermission,
            "hasRadio" to hasRadio,
            "wifiOn" to (wifi?.isWifiEnabled == true),
            "wifi" to wifiInfo?.let {
                mapOf(
                    "ssid" to if (location && locationOn) it.ssid
                        ?.takeUnless { name -> name == WifiManager.UNKNOWN_SSID }
                        ?.removeSurrounding("\"") else null,
                    "frequency" to it.frequency.takeIf { mhz -> mhz > 0 },
                    "rssi" to it.rssi.takeIf { rssi -> rssi in -126..0 },
                    "phy" to it.linkSpeed.takeIf { rate -> rate > 0 },
                    "rxPhy" to if (Build.VERSION.SDK_INT >= 29) {
                        it.rxLinkSpeedMbps.takeIf { rate -> rate > 0 }
                    } else null,
                    "txPhy" to if (Build.VERSION.SDK_INT >= 29) {
                        it.txLinkSpeedMbps.takeIf { rate -> rate > 0 }
                    } else null,
                )
            },
            "internet" to mapOf(
                "transport" to transport,
                "addresses" to link?.linkAddresses?.map { it.toString() },
                "gateway" to link?.routes?.firstOrNull { it.isDefaultRoute && it.hasGateway() }
                    ?.gateway?.hostAddress,
                "dns" to link?.dnsServers?.mapNotNull { it.hostAddress },
                "downKbps" to caps?.linkDownstreamBandwidthKbps?.takeIf { it > 0 },
                "upKbps" to caps?.linkUpstreamBandwidthKbps?.takeIf { it > 0 },
                "status" to when {
                    caps == null -> "noConnection"
                    caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL) -> "portal"
                    caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) -> "validated"
                    else -> "notValidated"
                },
            ),
            "phone" to mapOf(
                "airplane" to (Settings.Global.getInt(
                    context.contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0,
                ) == 1),
                "dataSaver" to when (connectivity?.restrictBackgroundStatus) {
                    ConnectivityManager.RESTRICT_BACKGROUND_STATUS_ENABLED,
                    ConnectivityManager.RESTRICT_BACKGROUND_STATUS_WHITELISTED -> true
                    ConnectivityManager.RESTRICT_BACKGROUND_STATUS_DISABLED -> false
                    else -> null
                },
                "batterySaver" to context.getSystemService(PowerManager::class.java)?.isPowerSaveMode,
                "dataState" to runCatching { dataPhone?.dataState }.getOrNull()?.let {
                    when (it) {
                        TelephonyManager.DATA_CONNECTED -> "available"
                        TelephonyManager.DATA_DISCONNECTED -> "noConnection"
                        TelephonyManager.DATA_CONNECTING -> "connecting"
                        TelephonyManager.DATA_SUSPENDED -> "suspended"
                        else -> null
                    }
                },
                "dataEnabled" to if (phonePermission && Build.VERSION.SDK_INT >= 26) {
                    runCatching { dataPhone?.isDataEnabled }.getOrNull()
                } else null,
                "carrier" to runCatching { dataPhone?.networkOperatorName }
                    .getOrNull()?.takeIf { it.isNotBlank() },
                "roaming" to runCatching { dataPhone?.isNetworkRoaming }.getOrNull(),
                "radioType" to if (phonePermission && Build.VERSION.SDK_INT >= 24) {
                    runCatching { radioType(dataPhone?.dataNetworkType) }.getOrNull()
                } else null,
                "subscriptions" to if (hasRadio && phonePermission) subscriptions(dataSim) else null,
            ),
            "cells" to if (hasRadio && location && locationOn && Build.VERSION.SDK_INT >= 29) {
                runCatching { telephony?.allCellInfo.orEmpty().take(40).mapNotNull(::cell) }
                    .getOrNull()
            } else null,
        )
    }

    private fun radioType(type: Int?): String? = when (type) {
        TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"
        TelephonyManager.NETWORK_TYPE_NR -> "5G NR"
        TelephonyManager.NETWORK_TYPE_HSPAP, TelephonyManager.NETWORK_TYPE_HSPA,
        TelephonyManager.NETWORK_TYPE_HSDPA, TelephonyManager.NETWORK_TYPE_HSUPA,
        TelephonyManager.NETWORK_TYPE_UMTS, TelephonyManager.NETWORK_TYPE_EVDO_0,
        TelephonyManager.NETWORK_TYPE_EVDO_A, TelephonyManager.NETWORK_TYPE_EVDO_B,
        TelephonyManager.NETWORK_TYPE_EHRPD, TelephonyManager.NETWORK_TYPE_TD_SCDMA -> "3G"
        TelephonyManager.NETWORK_TYPE_EDGE, TelephonyManager.NETWORK_TYPE_GPRS,
        TelephonyManager.NETWORK_TYPE_GSM, TelephonyManager.NETWORK_TYPE_CDMA,
        TelephonyManager.NETWORK_TYPE_1xRTT, TelephonyManager.NETWORK_TYPE_IDEN -> "2G"
        else -> null
    }

    private fun subscriptions(dataSim: Int): List<Map<String, Any?>>? = runCatching {
        context.getSystemService(SubscriptionManager::class.java)?.activeSubscriptionInfoList
            ?.sortedBy { it.simSlotIndex }?.map {
                mapOf(
                    "slot" to it.simSlotIndex.takeIf { slot -> slot >= 0 }?.plus(1),
                    "carrier" to it.carrierName?.toString(),
                    "mcc" to if (Build.VERSION.SDK_INT >= 29) it.mccString else null,
                    "mnc" to if (Build.VERSION.SDK_INT >= 29) it.mncString else null,
                    "data" to (it.subscriptionId == dataSim),
                )
            }
    }.getOrNull()

    private fun cell(info: CellInfo): Map<String, Any?>? {
        val metrics = when (info) {
            is CellInfoLte -> {
                val identity = info.cellIdentity
                val signal = info.cellSignalStrength
                val eci = valid(identity.ci)
                mapOf(
                    "radio" to "LTE",
                    "cellId" to eci,
                    "enb" to eci?.shr(8),
                    "sector" to eci?.and(255),
                    "pci" to valid(identity.pci),
                    "tac" to valid(identity.tac),
                    "channel" to valid(identity.earfcn),
                    "bands" to if (Build.VERSION.SDK_INT >= 30) identity.bands.toList() else null,
                    "bandwidthKHz" to valid(identity.bandwidth),
                    "timingAdvance" to valid(signal.timingAdvance),
                    "rsrp" to valid(signal.rsrp),
                    "rsrq" to valid(signal.rsrq),
                    "sinr" to valid(signal.rssnr),
                    "rssi" to valid(signal.rssi),
                )
            }
            is CellInfoNr -> {
                val identity = info.cellIdentity as android.telephony.CellIdentityNr
                val signal = info.cellSignalStrength as android.telephony.CellSignalStrengthNr
                mapOf(
                    "radio" to "NR",
                    "cellId" to identity.nci.takeUnless { it == Long.MAX_VALUE },
                    "pci" to valid(identity.pci),
                    "tac" to valid(identity.tac),
                    "channel" to valid(identity.nrarfcn),
                    "bands" to if (Build.VERSION.SDK_INT >= 30) identity.bands.toList() else null,
                    "rsrp" to valid(signal.ssRsrp),
                    "rsrq" to valid(signal.ssRsrq),
                    "sinr" to valid(signal.ssSinr),
                )
            }
            else -> return null
        }
        val ageMs = if (Build.VERSION.SDK_INT >= 30) {
            info.timestampMillis.takeIf { it > 0 }?.let {
                (SystemClock.elapsedRealtime() - it).coerceAtLeast(0)
            }
        } else null
        return metrics + mapOf(
            "registered" to info.isRegistered,
            "primary" to (info.cellConnectionStatus == CellInfo.CONNECTION_PRIMARY_SERVING),
            "ageMs" to ageMs,
        )
    }

    private fun valid(value: Int) = value.takeUnless { it == CellInfo.UNAVAILABLE }

    fun nearby(refresh: Boolean, respond: (Map<String, Any?>) -> Unit) {
        val state = when {
            wifi?.isWifiEnabled != true -> "radioOff"
            !granted(Manifest.permission.ACCESS_FINE_LOCATION) -> "locationRequired"
            !locationEnabled() -> "locationOff"
            else -> null
        }
        if (state != null || !refresh || scanCallback != null) {
            respond(scanResult(state ?: "cached"))
            return
        }
        val filter = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(scanReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            context.registerReceiver(scanReceiver, filter)
        }
        scanCallback = respond
        scanStartedUs = SystemClock.elapsedRealtimeNanos() / 1000
        if (runCatching { wifi?.startScan() }.getOrNull() == true) {
            handler.postDelayed(scanTimeout, 7000)
        } else {
            finishScan(false)
        }
    }

    fun finishScan(updated: Boolean) {
        val callback = scanCallback ?: return
        scanCallback = null
        context.unregisterReceiver(scanReceiver)
        handler.removeCallbacks(scanTimeout)
        callback(scanResult(if (updated) "fresh" else "cached"))
    }

    private fun readScan() = runCatching { wifi?.scanResults.orEmpty() }.getOrDefault(emptyList())

    private fun connectedWifi() = if (wifi?.isWifiEnabled == true) {
        runCatching { wifi.connectionInfo }.getOrNull()
            ?.takeIf { it.supplicantState == android.net.wifi.SupplicantState.COMPLETED }
    } else null

    private fun scanResult(state: String): Map<String, Any?> {
        val entries = if (state == "cached" || state == "fresh") readScan() else emptyList()
        val connected = connectedWifi()
        val current = entries.firstOrNull { it.BSSID == connected?.bssid }
        val nowUs = SystemClock.elapsedRealtimeNanos() / 1000
        return mapOf(
            "state" to state,
            "frequency" to connected?.frequency?.takeIf { it > 0 },
            "widthKnown" to (current != null && spans(current).isNotEmpty()),
            "networks" to entries.sortedByDescending { it.level }.take(120).map { ap ->
                mapOf(
                    "ssid" to ap.SSID,
                    "frequency" to ap.frequency,
                    "rssi" to ap.level,
                    "ageSeconds" to (nowUs - ap.timestamp).coerceAtLeast(0) / 1_000_000,
                    "role" to when {
                        current != null && ap.BSSID == current.BSSID -> "connected"
                        ap.frequency == connected?.frequency -> "sameChannel"
                        current != null && overlaps(current, ap) -> "overlap"
                        else -> null
                    },
                )
            },
        )
    }

    private fun overlaps(first: ScanResult, second: ScanResult): Boolean =
        spans(first).any { a ->
            spans(second).any { b -> a.first < b.last && b.first < a.last }
        }

    private fun spans(result: ScanResult): List<IntRange> {
        fun range(center: Int, width: Int) = (center - width / 2)..(center + width / 2)
        val center = result.centerFreq0.takeIf { it > 0 } ?: result.frequency
        return when (result.channelWidth) {
            ScanResult.CHANNEL_WIDTH_40MHZ -> listOf(range(center, 40))
            ScanResult.CHANNEL_WIDTH_80MHZ -> listOf(range(center, 80))
            ScanResult.CHANNEL_WIDTH_160MHZ -> listOf(range(center, 160))
            ScanResult.CHANNEL_WIDTH_80MHZ_PLUS_MHZ -> listOfNotNull(
                range(center, 80), result.centerFreq1.takeIf { it > 0 }?.let { range(it, 80) },
            )
            ScanResult.CHANNEL_WIDTH_320MHZ -> listOf(range(center, 320))
            ScanResult.CHANNEL_WIDTH_20MHZ -> listOf(range(result.frequency, 20))
            else -> emptyList()
        }
    }

    /**
     * How safe the current connection looks: the Wi-Fi's security type, a
     * captive login page, whether a VPN is running and whether Private DNS
     * (encrypted DNS) is on. Nothing leaves the device.
     */
    fun wifiSafety(): Map<String, Any?> {
        val network = connectivity?.activeNetwork
        val caps = network?.let { connectivity?.getNetworkCapabilities(it) }
        val link = network?.let { connectivity?.getLinkProperties(it) }
        val vpn = runCatching {
            connectivity?.allNetworks.orEmpty().any {
                connectivity?.getNetworkCapabilities(it)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true
            }
        }.getOrDefault(false)
        val wifiNetwork = runCatching {
            connectivity?.allNetworks.orEmpty().firstOrNull {
                connectivity?.getNetworkCapabilities(it)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
            }
        }.getOrNull()
        val wifiCaps = wifiNetwork?.let { connectivity?.getNetworkCapabilities(it) }
        val info = connectedWifi()
        val location = granted(Manifest.permission.ACCESS_FINE_LOCATION) && locationEnabled()
        var security: String? = null
        if (info != null && Build.VERSION.SDK_INT >= 31) {
            security = when (info.currentSecurityType) {
                android.net.wifi.WifiInfo.SECURITY_TYPE_OPEN -> "open"
                android.net.wifi.WifiInfo.SECURITY_TYPE_OWE -> "owe"
                android.net.wifi.WifiInfo.SECURITY_TYPE_WEP -> "wep"
                android.net.wifi.WifiInfo.SECURITY_TYPE_PSK -> "wpa2"
                android.net.wifi.WifiInfo.SECURITY_TYPE_SAE -> "wpa3"
                android.net.wifi.WifiInfo.SECURITY_TYPE_EAP,
                android.net.wifi.WifiInfo.SECURITY_TYPE_EAP_WPA3_ENTERPRISE,
                android.net.wifi.WifiInfo.SECURITY_TYPE_EAP_WPA3_ENTERPRISE_192_BIT,
                android.net.wifi.WifiInfo.SECURITY_TYPE_PASSPOINT_R1_R2,
                android.net.wifi.WifiInfo.SECURITY_TYPE_PASSPOINT_R3 -> "enterprise"
                else -> null
            }
        }
        if (info != null && security == null) {
            // Older Android: read the flags of the scan entry for this access point.
            val entry = readScan().firstOrNull { it.BSSID != null && it.BSSID == info.bssid }
            security = entry?.capabilities?.let(::securityFromFlags)
        }
        return mapOf(
            "connection" to if (wifiNetwork != null) "wifi" else transport(caps).let {
                if (it == "vpn") "otherConnection" else it
            },
            "wifiConnected" to (info != null),
            "ssid" to if (location) info?.ssid
                ?.takeUnless { it == WifiManager.UNKNOWN_SSID }
                ?.removeSurrounding("\"") else null,
            "security" to security,
            "vpn" to vpn,
            "captivePortal" to ((wifiCaps ?: caps)
                ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL) == true),
            "privateDns" to if (Build.VERSION.SDK_INT >= 28) link?.isPrivateDnsActive else null,
            "privateDnsServer" to if (Build.VERSION.SDK_INT >= 28) link?.privateDnsServerName else null,
        )
    }

    private fun securityFromFlags(flags: String): String = when {
        flags.contains("EAP") -> "enterprise"
        flags.contains("SAE") -> "wpa3"
        flags.contains("OWE") -> "owe"
        flags.contains("RSN") || flags.contains("WPA2") -> "wpa2"
        flags.contains("WPA") -> "wpa"
        flags.contains("WEP") -> "wep"
        else -> "open"
    }

    /** What the phone is: model, Android version, processor, memory, storage and Wi-Fi standard. Nothing leaves the device. */
    fun deviceInfo(): Map<String, Any?> {
        val memory = context.getSystemService(ActivityManager::class.java)?.let { manager ->
            ActivityManager.MemoryInfo().also { manager.getMemoryInfo(it) }
        }
        val data = runCatching { android.os.StatFs(android.os.Environment.getDataDirectory().path) }.getOrNull()
        val cpuinfo = runCatching { java.io.File("/proc/cpuinfo").readText() }.getOrDefault("")
        fun cpuValue(key: String) = cpuinfo.lineSequence()
            .firstOrNull { it.substringBefore(':').trim().equals(key, ignoreCase = true) }
            ?.substringAfter(':')?.trim()?.takeIf { it.isNotEmpty() }
        val cores = Runtime.getRuntime().availableProcessors()
        val maxKhz = (0 until cores).mapNotNull { index ->
            runCatching {
                java.io.File("/sys/devices/system/cpu/cpu$index/cpufreq/cpuinfo_max_freq").readText().trim().toLong()
            }.getOrNull()
        }.maxOrNull()
        val soc = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(Build.SOC_MANUFACTURER, Build.SOC_MODEL)
                .filter { it.isNotBlank() && it != Build.UNKNOWN }
                .joinToString(" ").takeIf { it.isNotBlank() }
        } else null
        val info = connectedWifi()
        val standard = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && info != null) {
            when (info.wifiStandard) {
                android.net.wifi.ScanResult.WIFI_STANDARD_LEGACY -> "802.11a/b/g"
                android.net.wifi.ScanResult.WIFI_STANDARD_11N -> "802.11n"
                android.net.wifi.ScanResult.WIFI_STANDARD_11AC -> "802.11ac"
                android.net.wifi.ScanResult.WIFI_STANDARD_11AX -> "802.11ax"
                android.net.wifi.ScanResult.WIFI_STANDARD_11AD -> "802.11ad"
                8 -> "802.11be"
                else -> null
            }
        } else null
        val bands = mutableListOf("2.4 GHz")
        if (wifi?.is5GHzBandSupported == true) bands.add("5 GHz")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && wifi?.is6GHzBandSupported == true) bands.add("6 GHz")
        val battery = context.getSystemService(android.os.BatteryManager::class.java)
        val metrics = context.resources.displayMetrics
        val deviceName = runCatching {
            Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
        }.getOrNull()
        return mapOf(
            "name" to deviceName,
            "manufacturer" to Build.MANUFACTURER.replaceFirstChar { it.uppercase() },
            "model" to Build.MODEL,
            "osName" to "Android ${Build.VERSION.RELEASE}",
            "osVersion" to "API ${Build.VERSION.SDK_INT}",
            "osBuild" to Build.DISPLAY,
            "securityPatch" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) Build.VERSION.SECURITY_PATCH else null,
            "kernel" to System.getProperty("os.version"),
            "architecture" to Build.SUPPORTED_ABIS.firstOrNull(),
            "cpu" to (soc ?: cpuValue("Hardware") ?: cpuValue("model name") ?: Build.HARDWARE),
            "threads" to cores,
            "maxClockMhz" to maxKhz?.div(1000),
            "ramTotalBytes" to memory?.totalMem,
            "ramFreeBytes" to memory?.availMem,
            "storageTotalBytes" to data?.totalBytes,
            "storageFreeBytes" to data?.availableBytes,
            "uptimeSeconds" to SystemClock.elapsedRealtime() / 1000,
            "wifiStandard" to standard,
            "wifiSupported" to bands.joinToString(", "),
            "batteryPercent" to battery?.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY)?.takeIf { it in 0..100 },
            "charging" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) battery?.isCharging else null,
            "screen" to "${metrics.widthPixels} x ${metrics.heightPixels}",
        )
    }
}
