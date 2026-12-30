package com.rayclip.app

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.drawable.Drawable
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.OvershootInterpolator
import androidx.core.content.ContextCompat
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.UiAssets

/**
 * The floating bubble's visual. States:
 *  - IDLE     → blue disc + send icon
 *  - SENDING  → icon dimmed + a rotating arc (spinner)
 *  - RESULT   → a ring sweeps to full, then a glyph pops in:
 *               OK = green check, WARN = amber "!", FAIL = red ✕
 * Reverts to IDLE ~1.5s after a result.
 */
class BubbleView(context: Context) : View(context) {

    enum class Result { OK, WARN, FAIL }
    private enum class State { IDLE, SENDING, RESULT }

    private var state = State.IDLE
    private var resultKind = Result.OK
    private val theme = RemoteUi.current.theme
    private val look = RemoteUi.current.bubble
    private val successColor = theme.color("success")
    private val warningColor = theme.color("warning")
    private val errorColor = theme.color("error")
    private val iconColor = look.iconColor?.let(theme::resolve)
        ?: ContextCompat.getColor(context, R.color.rayclip_bubble_icon)
    private val sendingColor = look.iconColor?.let(theme::resolve)
        ?: ContextCompat.getColor(context, R.color.rayclip_bubble_sending)
    private val idleBorderColor = look.border?.let(theme::resolve) ?: Color.BLACK

    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL; color = look.background?.let(theme::resolve) ?: Color.WHITE
    }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND
    }
    private val glyphPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND; color = Color.WHITE
    }
    private val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL; color = Color.WHITE
    }

    private val strokeW = dp(3.5f)
    private val ringRect = RectF()
    private val glyphPath = Path()
    private val icon: Drawable? =
        ContextCompat.getDrawable(context, UiAssets.ICONS[look.icon] ?: R.drawable.ic_lc_send)?.mutate()?.apply {
            setTint(iconColor)
        }

    private var spinAngle = 0f
    private var completion = 0f
    private var spinner: ValueAnimator? = null
    private var completer: ValueAnimator? = null
    // Overshoot the glyph so the check/✕/! "pops" in with a little exaggeration.
    private val glyphOvershoot = OvershootInterpolator(2.2f)
    private val main = Handler(Looper.getMainLooper())
    private val revert = Runnable { state = State.IDLE; invalidate() }

    init {
        ringPaint.strokeWidth = strokeW
        glyphPaint.strokeWidth = dp(3f)
    }

    fun setSending() {
        cancelAnims()
        main.removeCallbacks(revert)
        state = State.SENDING
        spinner = ValueAnimator.ofFloat(0f, 360f).apply {
            duration = 900
            repeatCount = ValueAnimator.INFINITE
            interpolator = LinearInterpolator()
            addUpdateListener { spinAngle = it.animatedValue as Float; invalidate() }
            start()
        }
        invalidate()
    }

    fun showResult(kind: Result) {
        cancelAnims()
        state = State.RESULT
        resultKind = kind
        completion = 0f
        completer = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 420
            interpolator = DecelerateInterpolator()
            addUpdateListener { completion = it.animatedValue as Float; invalidate() }
            start()
        }
        main.removeCallbacks(revert)
        main.postDelayed(revert, 1500)
    }

    private fun cancelAnims() {
        spinner?.cancel(); spinner = null
        completer?.cancel(); completer = null
    }

    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        cancelAnims()
        main.removeCallbacks(revert)
    }

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        ringRect.set(strokeW, strokeW, w - strokeW, h - strokeW)
    }

    override fun onDraw(canvas: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        canvas.drawCircle(cx, cy, minOf(width, height) / 2f - strokeW, bgPaint)

        when (state) {
            State.IDLE -> {
                ringPaint.color = idleBorderColor
                canvas.drawOval(ringRect, ringPaint)
                drawIcon(canvas, 1f)
            }
            State.SENDING -> {
                drawIcon(canvas, 0.45f)
                ringPaint.color = sendingColor
                canvas.drawArc(ringRect, spinAngle, 270f, false, ringPaint)
            }
            State.RESULT -> drawResult(canvas, cx, cy)
        }
    }

    private fun drawIcon(canvas: Canvas, alpha: Float) {
        val d = icon ?: return
        val size = (minOf(width, height) * 0.42f).toInt()
        val l = (width - size) / 2
        val t = (height - size) / 2
        d.setBounds(l, t, l + size, t + size)
        d.alpha = (alpha * 255).toInt()
        d.draw(canvas)
    }

    private fun drawResult(canvas: Canvas, cx: Float, cy: Float) {
        val color = when (resultKind) {
            Result.OK -> successColor
            Result.WARN -> warningColor
            Result.FAIL -> errorColor
        }
        // Ring sweeps to full over the first 60% of the animation.
        ringPaint.color = color
        glyphPaint.color = color
        dotPaint.color = color
        val ringP = (completion / 0.6f).coerceAtMost(1f)
        canvas.drawArc(ringRect, -90f, 360f * ringP, false, ringPaint)

        // Glyph pops in over the last 40%, with an overshoot for that satisfying snap.
        val gRaw = ((completion - 0.6f) / 0.4f).coerceIn(0f, 1f)
        if (gRaw <= 0f) return
        val g = glyphOvershoot.getInterpolation(gRaw)
        val r = minOf(width, height) * 0.17f * g
        glyphPath.reset()
        when (resultKind) {
            Result.OK -> {
                glyphPath.moveTo(cx - r, cy + r * 0.05f)
                glyphPath.lineTo(cx - r * 0.25f, cy + r * 0.75f)
                glyphPath.lineTo(cx + r, cy - r * 0.7f)
                canvas.drawPath(glyphPath, glyphPaint)
            }
            Result.FAIL -> {
                glyphPath.moveTo(cx - r, cy - r); glyphPath.lineTo(cx + r, cy + r)
                glyphPath.moveTo(cx + r, cy - r); glyphPath.lineTo(cx - r, cy + r)
                canvas.drawPath(glyphPath, glyphPaint)
            }
            Result.WARN -> {
                glyphPath.moveTo(cx, cy - r); glyphPath.lineTo(cx, cy + r * 0.35f)
                canvas.drawPath(glyphPath, glyphPaint)
                canvas.drawCircle(cx, cy + r * 0.85f, glyphPaint.strokeWidth * 0.6f, dotPaint)
            }
        }
    }

    private fun dp(v: Float): Float =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)
}
