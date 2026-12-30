package com.maviq.app

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log

/**
 * Some phone makers have their own switch for whether a closed app may start
 * again. Apps can neither read nor change it, only open its screen.
 */
object Autostart {
    private val screens = mapOf(
        "vivo" to listOf(
            "com.vivo.permissionmanager/.activity.BgStartUpManagerActivity",
            "com.iqoo.secure/.ui.phoneoptimize.BgStartUpManager",
            "com.iqoo.secure/.ui.phoneoptimize.AddWhiteListActivity",
        ),
        "xiaomi" to listOf("com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity"),
        "oppo" to listOf(
            "com.coloros.safecenter/.permission.startup.StartupAppListActivity",
            "com.coloros.safecenter/.startupapp.StartupAppListActivity",
            "com.oppo.safe/.permission.startup.StartupAppListActivity",
        ),
        "huawei" to listOf("com.huawei.systemmanager/.startupmgr.ui.StartupNormalAppListActivity"),
        "honor" to listOf("com.hihonor.systemmanager/.startupmgr.ui.StartupNormalAppListActivity"),
    )

    private fun maker() = when (val m = Build.MANUFACTURER.lowercase()) {
        "iqoo" -> "vivo"
        "redmi", "poco" -> "xiaomi"
        "realme", "oneplus" -> "oppo"
        else -> m
    }

    fun exists() = maker() in screens

    /** These screens differ between versions, so the app's own settings page is the last resort. */
    fun open(a: Activity) {
        val own = screens[maker()].orEmpty().map { Intent().setComponent(ComponentName.unflattenFromString(it)) }
        for (i in own + Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", a.packageName, null))) {
            try {
                return a.startActivity(i)
            } catch (e: Exception) {
                // Not on this version, or not open to other apps.
                Log.i("MaviqAlarms", "No screen ${i.component?.shortClassName}: ${e.javaClass.simpleName}")
            }
        }
    }
}
