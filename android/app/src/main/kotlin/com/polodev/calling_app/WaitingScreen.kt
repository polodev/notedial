package com.polodev.calling_app

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.Space
import android.widget.TextView

/**
 * A plain call screen that needs no Flutter. It covers the moment before
 * Flutter has drawn, so a ringing call can be answered straight away.
 */
@SuppressLint("ViewConstructor", "SetTextI18n")
class WaitingScreen(context: Context) : LinearLayout(context) {
    private val dark = resources.configuration.uiMode and
        Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val status = text(16f)
    private val who = text(28f)
    private val answer = button("Answer", 0xFF137A3A.toInt(), 0f) { Calls.answerRinging() }

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        isClickable = true // Nothing underneath should get the touches.
        setBackgroundColor(if (dark) 0xFF101510.toInt() else 0xFFEBEFE7.toInt())
        setPadding(dp(16), dp(84), dp(16), dp(72))
        addView(status)
        addView(who)
        addView(Space(context), LayoutParams(MATCH_PARENT, 0, 1f))
        val buttons = LinearLayout(context)
        buttons.addView(button("Decline", 0xFFC5221F.toInt(), 135f) { Calls.hangUpFirst() }, LayoutParams(0, WRAP_CONTENT, 1f))
        buttons.addView(answer, LayoutParams(0, WRAP_CONTENT, 1f))
        addView(buttons, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
    }

    fun update() {
        status.text = if (Calls.ringing) "Incoming call" else ""
        who.text = Calls.firstTitle
        answer.visibility = if (Calls.ringing) VISIBLE else GONE
    }

    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()

    private fun text(size: Float) = TextView(context).apply {
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(if (dark) Color.WHITE else Color.BLACK)
    }

    private fun button(label: String, color: Int, turn: Float, onTap: () -> Unit) = LinearLayout(context).apply {
        orientation = VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        val icon = ImageView(context).apply {
            setImageResource(R.drawable.ic_call)
            rotation = turn
            setPadding(dp(21), dp(21), dp(21), dp(21))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(color)
            }
            contentDescription = label
            setOnClickListener { onTap() }
        }
        addView(icon, LayoutParams(dp(76), dp(76)))
        addView(text(14f).apply { text = label })
    }
}
