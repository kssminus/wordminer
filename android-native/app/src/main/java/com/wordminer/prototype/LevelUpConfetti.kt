package com.wordminer.prototype

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.os.SystemClock
import android.view.View
import kotlin.random.Random

internal class LevelUpConfetti(context: Context) : View(context) {
    private data class Piece(val left: Boolean, val across: Float, val lift: Float, val spin: Float, val color: Int)

    private val paint = Paint()
    private val colors = intArrayOf(0xffffc875.toInt(), 0xfff08c77.toInt(), 0xff9ee4ac.toInt(), 0xff91cef0.toInt())
    private val random = Random.Default
    private val pieces = List(38) { index ->
        Piece(index % 2 == 0, 0.15f + random.nextFloat() * 0.35f,
            0.65f + random.nextFloat() * 1.3f, (random.nextFloat() - 0.5f) * 540f, colors[index % colors.size])
    }
    private var startedAt = 0L

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        startedAt = SystemClock.uptimeMillis()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (!ValueAnimator.areAnimatorsEnabled()) return
        val elapsed = (SystemClock.uptimeMillis() - startedAt) / 950f
        if (elapsed >= 1f) return

        val size = resources.displayMetrics.density * 3
        val fade = ((1f - elapsed) * 4).coerceAtMost(1f)
        for (piece in pieces) {
            val x = if (piece.left) width * (0.07f + piece.across * elapsed)
                else width * (0.93f - piece.across * elapsed)
            val y = height * (0.82f - piece.lift * elapsed + 1.35f * elapsed * elapsed)
            val saved = canvas.save()
            canvas.rotate(piece.spin * elapsed, x, y)
            paint.color = piece.color
            paint.alpha = (fade * 235).toInt()
            canvas.drawRect(x - size, y - size / 2, x + size, y + size / 2, paint)
            canvas.restoreToCount(saved)
        }
        postInvalidateOnAnimation()
    }
}
