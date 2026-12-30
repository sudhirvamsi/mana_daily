package com.maviq.app

import android.content.Context
import android.view.View
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/** An empty view of system glass, which Flutter lays behind its floating bar. */
class GlassBackdrop(context: Context, private val onFailed: () -> Unit) : View(context), PlatformView {
    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        refresh()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        refresh()
    }

    private fun refresh() {
        if (!isAttachedToWindow || width == 0 || height == 0) return
        if (!VivoGlass.apply(this, height / 2f)) onFailed()
    }

    override fun getView(): View = this

    override fun dispose() = VivoGlass.clear(this)

    companion object {
        fun register(context: Context, engine: FlutterEngine) {
            val app = context.applicationContext
            val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "maviq/glass")
            channel.setMethodCallHandler { call, result ->
                if (call.method == "available") result.success(VivoGlass.isAvailable(app)) else result.notImplemented()
            }
            engine.platformViewsController.registry.registerViewFactory(
                "maviq/glass",
                object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
                        GlassBackdrop(context) { channel.invokeMethod("failed", null) }
                },
            )
        }
    }
}
