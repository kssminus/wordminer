package com.wordminer.prototype

import android.app.Activity
import android.app.Dialog
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.graphics.drawable.StateListDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

internal class NativeUi(private val activity: Activity) {
    val background = Color.rgb(23, 20, 27)
    val panel = Color.rgb(42, 33, 43)
    val control = Color.rgb(73, 54, 63)
    val outline = Color.rgb(125, 87, 76)
    val text = Color.rgb(253, 240, 212)
    val muted = Color.rgb(211, 181, 162)
    val gold = Color.rgb(255, 192, 106)
    val green = Color.rgb(167, 225, 163)
    var onButtonPressed: (() -> Unit)? = null

    fun dp(value: Int): Int = (value * activity.resources.displayMetrics.density + 0.5f).toInt()
    fun readableTextSize(baseSp: Int): Float = baseSp * 1.5f

    fun shape(color: Int, border: Int? = null, radius: Int = 10) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
        border?.let { setStroke(dp(1), it) }
    }

    fun column() = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }

    fun row() = LinearLayout(activity).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
    }

    fun label(value: String, size: Int = 16, color: Int = text, bold: Boolean = false) =
        TextView(activity).apply {
            this.text = value
            textSize = readableTextSize(size)
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
        }

    fun button(title: String, primary: Boolean = false, pressSound: Boolean = true, action: () -> Unit) =
        Button(activity).apply {
            text = title
            isAllCaps = false
            textSize = readableTextSize(14)
            val enabledText = if (primary) this@NativeUi.background else this@NativeUi.text
            val disabled = intArrayOf(-android.R.attr.state_enabled)
            setTextColor(ColorStateList(arrayOf(disabled, intArrayOf()), intArrayOf(muted, enabledText)))
            background = StateListDrawable().apply {
                addState(disabled, shape(panel))
                addState(intArrayOf(), RippleDrawable(
                    ColorStateList.valueOf(0x33ffffff),
                    shape(if (primary) gold else control, if (primary) null else outline),
                    null,
                ))
            }
            minWidth = 0
            minHeight = dp(48)
            setPadding(dp(8), dp(4), dp(8), dp(4))
            isSoundEffectsEnabled = false
            setOnClickListener {
                if (pressSound) onButtonPressed?.invoke()
                action()
            }
        }

    fun add(parent: LinearLayout, view: View, top: Int = 0) {
        parent.addView(view, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(top) })
    }

    fun addWeighted(row: LinearLayout, view: View, gap: Int = 0, weight: Float = 1f) {
        row.addView(view, LinearLayout.LayoutParams(0, -2, weight).apply { marginStart = dp(gap) })
    }

    fun card() = column().apply {
        background = shape(panel, outline)
        setPadding(dp(14), dp(11), dp(14), dp(12))
    }

    fun dialog(title: String, onCancel: () -> Unit, celebrate: Boolean, populate: (LinearLayout) -> Unit): Dialog {
        val body = column()
        populate(body)
        val scroll = ScrollView(activity).apply {
            addView(body, ViewGroup.LayoutParams(-1, -2))
            isFillViewport = false
        }
        val frame = column().apply {
            background = shape(this@NativeUi.background, outline, 18)
            setPadding(dp(16), dp(14), dp(16), dp(16))
            val header = row()
            addWeighted(header, label(title, 21, gold, true).apply {
                if (android.os.Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
            })
            header.addView(button("×", action = onCancel).apply {
                contentDescription = "창 닫기"
            }, LinearLayout.LayoutParams(dp(48), dp(48)).apply { marginStart = dp(8) })
            add(this, header)
            addView(scroll, LinearLayout.LayoutParams(-1, -2, 1f).apply { topMargin = dp(12) })
        }
        val content = if (celebrate) FrameLayout(activity).apply {
            addView(frame, FrameLayout.LayoutParams(-1, -2))
            addView(LevelUpConfetti(activity), FrameLayout.LayoutParams(-1, dp(116), Gravity.TOP))
        } else frame
        return Dialog(activity).apply {
            setContentView(content)
            setCanceledOnTouchOutside(false)
            setOnCancelListener { onCancel() }
            window?.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            show()
            fitDialog(this, activity.resources.configuration)
        }
    }

    fun fitDialog(dialog: Dialog, configuration: Configuration) {
        val maxWidth = if (configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) 640 else 480
        val width = minOf(configuration.screenWidthDp - 24, maxWidth).coerceAtLeast(1)
        dialog.window?.setLayout(dp(width), ViewGroup.LayoutParams.WRAP_CONTENT)
    }
}
