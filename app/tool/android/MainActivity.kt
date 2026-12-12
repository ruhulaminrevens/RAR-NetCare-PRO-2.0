package com.ruhulaminrevens.netcare_pro

import android.Manifest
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
                "openNetworkSettings" -> openSettings(
                    if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY
                    else Settings.ACTION_WIRELESS_SETTINGS,
                    result,
                )
                else -> result.notImplemented()
            }
        }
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
