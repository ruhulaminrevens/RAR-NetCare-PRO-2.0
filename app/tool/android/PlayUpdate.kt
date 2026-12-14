package com.ruhulaminrevens.netcare_pro

import android.app.Activity
import android.os.Build
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability

/** Google Play's own in-app update flow, used only when Play installed the app. */
class PlayUpdate(private val activity: Activity) {
    private val manager by lazy { AppUpdateManagerFactory.create(activity) }

    fun installedFromPlay(): Boolean = installer() == PLAY_STORE

    @Suppress("DEPRECATION")
    private fun installer(): String? = runCatching {
        val packages = activity.packageManager
        if (Build.VERSION.SDK_INT >= 30) {
            packages.getInstallSourceInfo(activity.packageName).installingPackageName
        } else {
            packages.getInstallerPackageName(activity.packageName)
        }
    }.getOrNull()

    fun check(done: (Map<String, Any?>) -> Unit) {
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                val availability = info.updateAvailability()
                done(
                    mapOf(
                        "available" to (availability == UpdateAvailability.UPDATE_AVAILABLE),
                        "inProgress" to inProgress(info),
                        "immediate" to info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE),
                        "versionCode" to info.availableVersionCode(),
                    ),
                )
            }
            .addOnFailureListener { done(mapOf("error" to "failed")) }
    }

    fun start(done: (Boolean) -> Unit) {
        manager.appUpdateInfo
            .addOnSuccessListener { info ->
                val ready = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE ||
                    inProgress(info)
                if (ready && info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)) {
                    done(launch(info))
                } else {
                    done(false)
                }
            }
            .addOnFailureListener { done(false) }
    }

    @Suppress("DEPRECATION")
    private fun launch(info: AppUpdateInfo): Boolean = runCatching {
        manager.startUpdateFlowForResult(
            info,
            activity,
            AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build(),
            REQUEST_CODE,
        )
    }.getOrDefault(false)

    private fun inProgress(info: AppUpdateInfo) =
        info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS

    companion object {
        const val PLAY_STORE = "com.android.vending"
        const val REQUEST_CODE = 4108
    }
}
