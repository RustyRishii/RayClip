package com.rayclip.app

import android.animation.ValueAnimator
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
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
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.uiText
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
    private var snoozeTarget: SnoozeTargetView? = null
    private var snoozeParams: WindowManager.LayoutParams? = null
    private var snapAnim: ValueAnimator? = null
    private var dismissing = false
    private lateinit var params: WindowManager.LayoutParams

    fun show() {
        if (view != null) return
        if (!canDrawOverlays(context)) return
        dismissing = false

        val size = dp(RemoteUi.current.bubble.size)
        val bubble = BubbleView(context).apply {
            elevation = dp(6).toFloat()
            contentDescription = context.uiText(R.string.bubble_desc)
        }

        params = WindowManager.LayoutParams(
            size, size,
            overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            val screenWidth = context.resources.displayMetrics.widthPixels
            val screenHeight = context.resources.displayMetrics.heightPixels
            x = screenWidth - size - dp(10)
            y = ((screenHeight - size) / 2f).toInt()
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

    val isShowing: Boolean get() = view != null

    fun hide() {
        val v = view ?: return
        view = null
        dismissing = false
        snapAnim?.cancel(); snapAnim = null
        hideSnoozeTarget(animated = false)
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
                    if (dismissing) return@setOnTouchListener true
                    val dx = event.rawX - touchX
                    val dy = event.rawY - touchY
                    if (abs(dx) > slop || abs(dy) > slop) {
                        if (!moved) {
                            showSnoozeTarget()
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
                    updateSnoozeTarget(event.rawX, event.rawY)
                    moved
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    handler.removeCallbacks(longPressRunnable)
                    if (dismissing) return@setOnTouchListener true
                    if (event.action == MotionEvent.ACTION_UP && moved && isInDismissZone(event.rawX, event.rawY, size)) {
                        dismissToSnooze(v)
                        return@setOnTouchListener true
                    }
                    hideSnoozeTarget(animated = true)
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

    private fun showSnoozeTarget() {
        if (snoozeTarget != null) return
        val width = dp(132)
        val height = dp(92)
        val screenWidth = context.resources.displayMetrics.widthPixels
        val screenHeight = context.resources.displayMetrics.heightPixels
        val target = SnoozeTargetView(context).apply {
            alpha = 0f
            scaleX = 0.86f
            scaleY = 0.86f
        }
        val lp = WindowManager.LayoutParams(
            width, height,
            overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = (screenWidth - width) / 2
            y = screenHeight - height - dp(122)
        }
        try {
            windowManager.addView(target, lp)
            snoozeTarget = target
            snoozeParams = lp
            target.animate()
                .alpha(1f)
                .scaleX(1f)
                .scaleY(1f)
                .setInterpolator(OvershootInterpolator(1.4f))
                .setDuration(180)
                .start()
        } catch (_: Exception) {
            snoozeTarget = null
            snoozeParams = null
        }
    }

    private fun updateSnoozeTarget(rawX: Float, rawY: Float) {
        snoozeTarget?.setActive(isInDismissZone(rawX, rawY, size = dp(52)))
    }

    private fun hideSnoozeTarget(animated: Boolean) {
        val target = snoozeTarget ?: return
        snoozeTarget = null
        snoozeParams = null
        val remove = Runnable {
            try { windowManager.removeView(target) } catch (_: Exception) {}
        }
        if (!animated) {
            remove.run()
            return
        }
        target.animate()
            .alpha(0f)
            .scaleX(0.86f)
            .scaleY(0.86f)
            .setInterpolator(DecelerateInterpolator())
            .setDuration(130)
            .withEndAction(remove)
            .start()
    }

    private fun isInDismissZone(rawX: Float, rawY: Float, size: Int): Boolean {
        val screenHeight = context.resources.displayMetrics.heightPixels
        val zoneTop = screenHeight - dp(292)
        val bubbleBottom = params.y + size
        return isOverSnoozeTarget(rawX, rawY) ||
            rawY >= zoneTop ||
            bubbleBottom >= screenHeight - dp(220)
    }

    private fun isOverSnoozeTarget(rawX: Float, rawY: Float): Boolean {
        val lp = snoozeParams ?: return false
        val cx = lp.x + lp.width / 2f
        val cy = lp.y + lp.height / 2f
        val dx = rawX - cx
        val dy = rawY - cy
        val radius = dp(76).toFloat()
        return dx * dx + dy * dy <= radius * radius
    }

    private fun dismissToSnooze(v: View) {
        if (dismissing) return
        dismissing = true
        snapAnim?.cancel()
        hideSnoozeTarget(animated = true)
        v.animate()
            .translationY(dp(28).toFloat())
            .scaleX(0.68f)
            .scaleY(0.68f)
            .alpha(0f)
            .setInterpolator(AnticipateInterpolator(1.25f))
            .setDuration(170)
            .withEndAction {
                try { windowManager.removeView(v) } catch (_: Exception) {}
                view = null
                dismissing = false
                onSnooze()
            }
            .start()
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

    private class SnoozeTargetView(context: Context) : View(context) {
        private val label = context.uiText(R.string.bubble_snooze_target)
        private var active = false
        private val circlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.argb(224, 28, 28, 28)
        }
        private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeWidth = dp(3.2f)
            color = Color.WHITE
        }
        private val iconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            strokeWidth = dp(2.8f)
            color = Color.WHITE
        }
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            textAlign = Paint.Align.CENTER
            textSize = dp(12f)
            color = Color.WHITE
            isFakeBoldText = true
        }
        private val rect = RectF()

        fun setActive(value: Boolean) {
            if (active == value) return
            active = value
            animate()
                .scaleX(if (active) 1.1f else 1f)
                .scaleY(if (active) 1.1f else 1f)
                .setInterpolator(OvershootInterpolator(1.3f))
                .setDuration(130)
                .start()
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val cx = width / 2f
            val cy = height * 0.42f
            val radius = dp(if (active) 31f else 27f)
            circlePaint.color = if (active) Color.BLACK else Color.argb(224, 28, 28, 28)
            ringPaint.color = Color.WHITE
            iconPaint.color = ringPaint.color
            textPaint.color = Color.WHITE

            canvas.drawCircle(cx, cy, radius, circlePaint)
            canvas.drawCircle(cx, cy, radius - dp(2f), ringPaint)
            drawSparkles(canvas, cx, cy, active)

            val clockRadius = dp(10f)
            canvas.drawCircle(cx, cy - dp(1f), clockRadius, iconPaint)
            canvas.drawLine(cx, cy - dp(1f), cx, cy - dp(7f), iconPaint)
            canvas.drawLine(cx, cy - dp(1f), cx + dp(5f), cy + dp(4f), iconPaint)
            rect.set(cx - dp(17f), cy + dp(15f), cx + dp(17f), cy + dp(24f))
            canvas.drawArc(rect, 210f, 120f, false, iconPaint)

            canvas.drawText(label, cx, height - dp(9f), textPaint)
        }

        private fun drawSparkles(canvas: Canvas, cx: Float, cy: Float, active: Boolean) {
            val offset = if (active) dp(34f) else dp(30f)
            iconPaint.strokeWidth = dp(2f)
            canvas.drawLine(cx - offset, cy - dp(15f), cx - offset, cy - dp(7f), iconPaint)
            canvas.drawLine(cx - offset - dp(4f), cy - dp(11f), cx - offset + dp(4f), cy - dp(11f), iconPaint)
            canvas.drawLine(cx + offset, cy + dp(5f), cx + offset, cy + dp(13f), iconPaint)
            canvas.drawLine(cx + offset - dp(4f), cy + dp(9f), cx + offset + dp(4f), cy + dp(9f), iconPaint)
            iconPaint.strokeWidth = dp(2.8f)
        }

        private fun dp(value: Float): Float =
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, resources.displayMetrics)
    }

    companion object {
        fun canDrawOverlays(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
    }
}
