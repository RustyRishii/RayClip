package io.rayclip.android

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageView
import kotlin.math.abs

/**
 * A draggable floating button drawn over other apps (chat-head style).
 *
 * Requires the "Display over other apps" permission (SYSTEM_ALERT_WINDOW),
 * which also exempts us from background-activity-launch limits — so a tap
 * can start [SendClipActivity] even though we're not the foreground app.
 *
 * Tap   -> send the current clipboard.
 * Drag  -> reposition; snaps to the nearest screen edge on release.
 */
class BubbleOverlay(
    private val context: Context,
    private val onSnooze: () -> Unit,
) {

    private val windowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var view: ImageView? = null
    private lateinit var params: WindowManager.LayoutParams

    fun show() {
        if (view != null) return
        if (!canDrawOverlays(context)) return

        val size = dp(52)
        val pad = dp(13)
        val bubble = ImageView(context).apply {
            setImageResource(android.R.drawable.ic_menu_send)
            setColorFilter(Color.WHITE)
            setPadding(pad, pad, pad, pad)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(BUBBLE_COLOR)
            }
            elevation = dp(6).toFloat()
            contentDescription = context.getString(R.string.bubble_desc)
        }

        params = WindowManager.LayoutParams(
            size, size,
            overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(8)
            y = dp(120)
        }

        attachTouchHandler(bubble, size)
        windowManager.addView(bubble, params)
        view = bubble
    }

    fun hide() {
        view?.let {
            try { windowManager.removeView(it) } catch (_: Exception) {}
        }
        view = null
    }

    private fun attachTouchHandler(bubble: View, size: Int) {
        val slop = ViewConfiguration.get(context).scaledTouchSlop
        val longPressTimeout = ViewConfiguration.getLongPressTimeout().toLong()
        val handler = Handler(Looper.getMainLooper())
        var initialX = 0
        var initialY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false
        var longPressed = false

        val longPressRunnable = Runnable {
            longPressed = true
            onSnooze()
        }

        bubble.setOnClickListener { launchSend() }
        bubble.setOnTouchListener { v, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    touchX = event.rawX
                    touchY = event.rawY
                    moved = false
                    longPressed = false
                    handler.postDelayed(longPressRunnable, longPressTimeout)
                    false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - touchX
                    val dy = event.rawY - touchY
                    if (abs(dx) > slop || abs(dy) > slop) {
                        moved = true
                        handler.removeCallbacks(longPressRunnable) // a drag, not a long-press
                    }
                    params.x = initialX + dx.toInt()
                    params.y = initialY + dy.toInt()
                    try { windowManager.updateViewLayout(v, params) } catch (_: Exception) {}
                    moved
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    handler.removeCallbacks(longPressRunnable)
                    when {
                        longPressed -> true   // snooze already fired; swallow the click
                        moved -> { snapToEdge(v, size); true }
                        else -> false         // a tap → let onClick fire
                    }
                }
                else -> false
            }
        }
    }

    private fun snapToEdge(v: View, size: Int) {
        val screenWidth = context.resources.displayMetrics.widthPixels
        val margin = dp(8)
        val center = params.x + size / 2
        params.x = if (center < screenWidth / 2) margin else screenWidth - size - margin
        try { windowManager.updateViewLayout(v, params) } catch (_: Exception) {}
    }

    private fun launchSend() {
        val intent = Intent(context, SendClipActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .addFlags(Intent.FLAG_ACTIVITY_NO_ANIMATION)
        context.startActivity(intent)
    }

    private fun overlayType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE

    private fun dp(value: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), context.resources.displayMetrics
    ).toInt()

    companion object {
        private val BUBBLE_COLOR = Color.parseColor("#1565C0")

        fun canDrawOverlays(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
    }
}
