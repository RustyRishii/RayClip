package io.rayclip.android

import android.animation.ValueAnimator
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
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
import android.view.animation.AnticipateInterpolator
import android.view.animation.DecelerateInterpolator
import android.view.animation.OvershootInterpolator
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
    private var view: BubbleView? = null
    private var snapAnim: ValueAnimator? = null
    private lateinit var params: WindowManager.LayoutParams

    fun show() {
        if (view != null) return
        if (!canDrawOverlays(context)) return

        val size = dp(52)
        val bubble = BubbleView(context).apply {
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

        // Entrance: pop in from nothing with an overshoot (anticipation + a
        // little exaggeration), so it feels alive rather than just appearing.
        bubble.scaleX = 0f
        bubble.scaleY = 0f
        bubble.alpha = 0f
        bubble.animate()
            .scaleX(1f).scaleY(1f).alpha(1f)
            .setInterpolator(OvershootInterpolator(2f))
            .setDuration(360)
            .start()
    }

    fun hide() {
        val v = view ?: return
        view = null
        snapAnim?.cancel(); snapAnim = null
        // Exit: a quick anticipate-and-shrink, then remove once it's gone.
        v.animate()
            .scaleX(0f).scaleY(0f).alpha(0f)
            .setInterpolator(AnticipateInterpolator(1.4f))
            .setDuration(200)
            .withEndAction { try { windowManager.removeView(v) } catch (_: Exception) {} }
            .start()
    }

    /** Update the bubble after a send completes (called via the service). */
    fun showResult(kind: BubbleView.Result) {
        view?.showResult(kind)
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

        bubble.setOnClickListener {
            (it as? BubbleView)?.setSending()   // instant feedback on tap
            launchSend()
        }
        bubble.setOnTouchListener { v, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    snapAnim?.cancel()
                    initialX = params.x
                    initialY = params.y
                    touchX = event.rawX
                    touchY = event.rawY
                    moved = false
                    longPressed = false
                    handler.postDelayed(longPressRunnable, longPressTimeout)
                    // Squash slightly on press — anticipation before the action.
                    v.animate().scaleX(0.9f).scaleY(0.9f)
                        .setInterpolator(DecelerateInterpolator()).setDuration(120).start()
                    false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - touchX
                    val dy = event.rawY - touchY
                    if (abs(dx) > slop || abs(dy) > slop) {
                        if (!moved) {
                            // First real movement: "lift" the bubble (secondary action).
                            v.animate().scaleX(1.08f).scaleY(1.08f)
                                .setInterpolator(DecelerateInterpolator()).setDuration(140).start()
                        }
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
                    // Spring back with an overshoot — the release "pop".
                    v.animate().scaleX(1f).scaleY(1f)
                        .setInterpolator(OvershootInterpolator(3f)).setDuration(260).start()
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
        val target = if (center < screenWidth / 2) margin else screenWidth - size - margin
        // Glide to the edge with a slight overshoot (slow-in/out + follow-through),
        // instead of teleporting there.
        snapAnim?.cancel()
        snapAnim = ValueAnimator.ofInt(params.x, target).apply {
            duration = 340
            interpolator = OvershootInterpolator(1.2f)
            addUpdateListener {
                params.x = it.animatedValue as Int
                try { windowManager.updateViewLayout(v, params) } catch (_: Exception) {}
            }
            start()
        }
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
        fun canDrawOverlays(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
    }
}
