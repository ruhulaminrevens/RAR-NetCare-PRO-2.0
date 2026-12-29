package com.ruhulaminrevens.netcare_pro

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val diagnostics by lazy { RadioDiagnostics(this) }
    private val discovery by lazy { LocalDiscovery(this) }
    private val google by lazy { GoogleAccount(this) }
    private val playUpdate by lazy { PlayUpdate(this) }
    private var permissionRequest: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "netcare/android_diagnostics",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "snapshot" -> result.success(diagnostics.snapshot())
                "monitorSample" -> result.success(diagnostics.monitorSample())
                "deviceInfo" -> result.success(diagnostics.deviceInfo())
                "wifiSafety" -> result.success(diagnostics.wifiSafety())
                "installedSigningFingerprint" -> result.success(installedSigningFingerprint())
                "scanDevices" -> discovery.start(call.argument<Boolean>("bluetooth") == true) {
                    result.success(it)
                }
                "stopDeviceScan" -> {
                    discovery.finish()
                    result.success(null)
                }
                "requestBluetooth" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        requestAccess(result, Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
                    } else {
                        requestAccess(result, Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)
                    }
                }
                "nearby" -> diagnostics.nearby(call.argument<Boolean>("refresh") == true) {
                    result.success(it)
                }
                "requestLocation" -> requestAccess(
                    result,
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                    Manifest.permission.ACCESS_FINE_LOCATION,
                )
                "requestPhone" -> requestAccess(result, Manifest.permission.READ_PHONE_STATE)
                "openLocationSettings" -> openSettings(Settings.ACTION_LOCATION_SOURCE_SETTINGS, result)
                "openAppSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.fromParts("package", packageName, null),
                    )
                    result.success(runCatching { startActivity(intent) }.isSuccess)
                }
                "openWifiSettings" -> openSettings(
                    if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_WIFI
                    else Settings.ACTION_WIFI_SETTINGS,
                    result,
                )
                "openNetworkSettings" -> openSettings(
                    if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY
                    else Settings.ACTION_WIRELESS_SETTINGS,
                    result,
                )
                "openWifiList" -> openSettings(Settings.ACTION_WIFI_SETTINGS, result)
                "openPrivateDns" -> openSettings(Settings.ACTION_WIRELESS_SETTINGS, result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "netcare/play_update",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "fromPlay" -> result.success(playUpdate.installedFromPlay())
                "check" -> playUpdate.check { result.success(it) }
                "start" -> playUpdate.start { result.success(it) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "netcare/account",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "signIn" -> {
                    val clientId = call.argument<String>("clientId")
                    if (clientId.isNullOrBlank()) {
                        result.success(mapOf("error" to "failed"))
                    } else {
                        google.signIn(clientId) { result.success(it) }
                    }
                }
                "signOut" -> google.signOut { result.success(null) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "netcare/live_meter",
        ).setMethodCallHandler { call, result ->
            val store = LiveUsageStore.get(this)
            when (call.method) {
                "status" -> result.success(liveStatus(store))
                "requestNotifications" -> {
                    if (Build.VERSION.SDK_INT >= 33 && !notificationsAllowed()) {
                        requestAccess(result, Manifest.permission.POST_NOTIFICATIONS)
                    } else {
                        result.success(null)
                    }
                }
                "start" -> {
                    store.bangla = call.argument<Boolean>("bangla") == true
                    store.enabled = true
                    val started = runCatching { LiveMeterService.start(this) }.isSuccess
                    if (!started) store.enabled = false
                    result.success(started)
                }
                "stop" -> {
                    store.enabled = false
                    LiveMeterService.stop(this)
                    result.success(null)
                }
                "language" -> {
                    store.bangla = call.argument<Boolean>("bangla") == true
                    result.success(null)
                }
                "openNotificationSettings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= 26) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            android.net.Uri.fromParts("package", packageName, null),
                        )
                    }
                    result.success(runCatching { startActivity(intent) }.isSuccess)
                }
                "openBackgroundSettings" -> result.success(openBackgroundSettings())
                else -> result.notImplemented()
            }
        }
    }

    /** The phone can end the meter or skip its start after a restart; put it back. */
    override fun onResume() {
        super.onResume()
        if (LiveUsageStore.get(this).enabled && !LiveMeterService.running) {
            runCatching { LiveMeterService.start(this) }
        }
    }

    /**
     * Opens the maker's Autostart page where the phone has one, or else this
     * app's own settings page, which holds the battery choice.
     */
    private fun openBackgroundSettings(): Boolean {
        val pages = listOf(
            "com.miui.securitycenter" to
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            "com.vivo.permissionmanager" to
                "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.coloros.safecenter" to
                "com.coloros.safecenter.startupapp.StartupAppListActivity",
            "com.huawei.systemmanager" to
                "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
        )
        val opened = pages.any { (app, page) ->
            runCatching {
                startActivity(Intent().setComponent(ComponentName(app, page)))
            }.isSuccess
        }
        return opened || runCatching {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    android.net.Uri.fromParts("package", packageName, null),
                ),
            )
        }.isSuccess
    }

    private fun notificationsAllowed(): Boolean =
        getSystemService(android.app.NotificationManager::class.java)?.areNotificationsEnabled() != false

    private fun liveStatus(store: LiveUsageStore): Map<String, Any> {
        store.rollDay()
        return mapOf(
            "enabled" to store.enabled,
            "running" to LiveMeterService.running,
            "notifications" to notificationsAllowed(),
            "down" to store.down,
            "up" to store.up,
        )
    }

    @Suppress("DEPRECATION")
    private fun installedSigningFingerprint(): String? = runCatching {
        val signatures = if (Build.VERSION.SDK_INT >= 28) {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                .signingInfo?.apkContentsSigners
        } else {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES).signatures
        }
        signatures?.singleOrNull()?.let { signature ->
            MessageDigest.getInstance("SHA-256").digest(signature.toByteArray())
                .joinToString("") { "%02x".format(it.toInt() and 0xff) }
        }
    }.getOrNull()

    private fun openSettings(action: String, result: MethodChannel.Result) {
        result.success(runCatching { startActivity(Intent(action)) }.isSuccess)
    }

    private fun requestAccess(result: MethodChannel.Result, vararg permissions: String) {
        if (permissionRequest != null) {
            result.error("permission_in_progress", "A permission request is already open", null)
            return
        }
        permissionRequest = result
        requestPermissions(permissions, 701)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 701) {
            permissionRequest?.success(null)
            permissionRequest = null
        }
    }

    override fun onDestroy() {
        diagnostics.finishScan(false)
        discovery.finish()
        permissionRequest?.success(null)
        permissionRequest = null
        super.onDestroy()
    }
}
