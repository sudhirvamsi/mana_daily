package com.maviq.app

import android.content.Context
import android.provider.Settings
import android.view.View

/**
 * System glass on OriginOS 7. Uses undocumented View methods that vivo added, so every call is
 * guarded. When apply() returns false, draw your normal background instead.
 */
object VivoGlass {
    private fun feature(name: String): Boolean = runCatching {
        Class.forName("android.util.FtFeature")
            .getMethod("isFeatureSupport", String::class.java)
            .invoke(null, name) as Boolean
    }.getOrDefault(false)

    private val supported by lazy { feature("vivo.software.glasseffectos7") }

    /** Whether this phone has the glass and the user has blur switched on. */
    fun isAvailable(context: Context): Boolean = supported && runCatching {
        Settings.System.getInt(context.contentResolver, "realtime_blur_state", 0) == 1
    }.getOrDefault(false)

    fun apply(view: View, radiusPx: Float): Boolean = runCatching {
        val resolver = view.context.contentResolver
        if (!isAvailable(view.context)) {
            clear(view)
            return false
        }
        // MAVIQ has only a light theme, so the light glass also when the phone is dark.
        val style = when (Settings.Secure.getInt(resolver, "vivo_textures_effects_state", 1)) {
            0 -> 409 // strong
            1 -> 410 // medium
            else -> 206 // soft, frosted
        }
        val int = Int::class.javaPrimitiveType
        val ok = View::class.java.getMethod("setMaterial", int, int)
            .invoke(view, style, 1) as Boolean // 1 = blur the content behind it in this window
        View::class.java.getMethod("setMaterialCornerRadius", Float::class.javaPrimitiveType)
            .invoke(view, radiusPx)
        View::class.java.getMethod("enableMaterialG2Style", Boolean::class.javaPrimitiveType)
            .invoke(view, true)
        ok
    }.getOrDefault(false)

    fun clear(view: View) {
        runCatching { View::class.java.getMethod("clearMaterial").invoke(view) }
    }
}
