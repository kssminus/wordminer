package com.wordminer.prototype

import android.app.Activity
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.InputType
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityManager
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import java.text.Normalizer

internal class QuizScreen(
    private val activity: Activity,
    private val ui: NativeUi,
    private val audio: GameAudio,
    private val course: Course,
    private val question: Question,
    private val onCancel: () -> Unit,
    private val onAnswer: (Question, Boolean, Boolean) -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val controls = mutableListOf<View>()
    private val tokenButtons = mutableListOf<View>()
    private val chosenTokens = mutableListOf<Int>()
    private val duration = recommendedDuration(question.timeMs)
    private var remainingMs = duration
    private var deadline = 0L
    private var running = false
    private var active = false
    private var closed = false
    private var ready = !question.playsAudio
    private var readVersion = 0

    private lateinit var timer: TextView
    private lateinit var gauge: ProgressBar
    private var audioStatus: TextView? = null
    private var replay: View? = null
    private var order: TextView? = null
    private var removeToken: View? = null
    private var submitOrder: View? = null
    private var choices: LinearLayout? = null
    private var choiceButtons: List<View> = emptyList()
    private var intro: View? = null
    private lateinit var prompt: View
    private lateinit var quit: View

    private val tick = object : Runnable {
        override fun run() {
            if (!running || closed) return
            remainingMs = (deadline - SystemClock.elapsedRealtime()).coerceAtLeast(0)
            renderTime()
            if (remainingMs == 0L) finish(false, true) else handler.postDelayed(this, 125)
        }
    }

    fun build(body: LinearLayout, introText: String? = null) {
        intro = introText?.let { ui.label(it, 13, ui.muted).also { label -> ui.add(body, label) } }
        timer = ui.label("", 14, ui.gold, true)
        gauge = ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = duration.toInt()
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        ui.add(body, timer)
        ui.add(body, gauge, 2)
        prompt = ui.label(question.prompt, 19, ui.text, true)
        ui.add(body, prompt, 12)
        if (question.playsAudio) {
            audioStatus = ui.label("발음 재생을 준비하고 있어요.", 14, ui.muted).also { ui.add(body, it, 7) }
            replay = ui.button("발음 다시 듣기") { readWord() }.also { ui.add(body, it, 7) }
        }
        when (question.mode) {
            QuestionMode.SPELLING -> spelling(body)
            QuestionMode.ORDER -> ordering(body)
            else -> {
                choices = ui.column().also { ui.add(body, it, 7) }
                choiceButtons = question.options.map { option ->
                    ui.button(option, pressSound = false) { submit(option) }.also(controls::add)
                }
            }
        }
        quit = ui.button("채광 그만두기") { onCancel() }
        ui.add(body, quit, 12)
        layoutChoices(activity.resources.configuration)
        renderTime()
        enableAnswers()
    }

    fun layoutChoices(configuration: Configuration) {
        val landscape = configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val compact = landscape && configuration.screenHeightDp < 420
        intro?.visibility = if (compact) View.GONE else View.VISIBLE
        quit.visibility = if (compact) View.GONE else View.VISIBLE // The dialog header always has a close button.
        (prompt.layoutParams as? LinearLayout.LayoutParams)?.let { params ->
            params.topMargin = ui.dp(if (compact) 5 else 12)
            prompt.layoutParams = params
        }
        val panel = choices ?: return
        choiceButtons.forEach { (it.parent as? ViewGroup)?.removeView(it) }
        panel.removeAllViews()
        if (landscape) {
            val columns = if (compact && choiceButtons.size == 5 && configuration.screenWidthDp >= 520) 3 else 2
            choiceButtons.chunked(columns).forEachIndexed { rowIndex, buttons ->
                val row = ui.row()
                buttons.forEachIndexed { index, button -> ui.addWeighted(row, button, if (index == 0) 0 else 6) }
                ui.add(panel, row, if (rowIndex == 0) 0 else if (compact) 4 else 7)
            }
        } else {
            choiceButtons.forEachIndexed { index, button -> ui.add(panel, button, if (index == 0) 0 else 7) }
        }
    }

    private fun spelling(body: LinearLayout) {
        val input = EditText(activity).apply {
            hint = if (course == Course.VIETNAMESE) "베트남어 입력" else "영어 입력"
            setTextColor(ui.text)
            setHintTextColor(ui.muted)
            textSize = ui.readableTextSize(20)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            setSingleLine(true)
            imeOptions = EditorInfo.IME_ACTION_DONE
            setOnEditorActionListener { _, action, event ->
                val done = action == EditorInfo.IME_ACTION_DONE ||
                    (event?.keyCode == KeyEvent.KEYCODE_ENTER && event.action == KeyEvent.ACTION_DOWN)
                if (done && text.isNotBlank()) submit(text.toString())
                done
            }
        }
        controls.add(input)
        ui.add(body, input, 5)
        if (course == Course.VIETNAMESE) {
            val glyphs = ui.row()
            for ((index, glyph) in "ăâđêôơư".withIndex()) {
                val key = ui.button(glyph.toString()) { editAtCursor(input, glyph.toString()) }
                key.setPadding(0, 0, 0, 0)
                controls.add(key)
                ui.addWeighted(glyphs, key, if (index == 0) 0 else 3)
            }
            ui.add(body, glyphs, 4)
            val tones = ui.row()
            TONE_MARKS.forEachIndexed { index, mark ->
                val key = ui.button("◌$mark") { addTone(input, mark) }
                key.contentDescription = TONE_NAMES[index]
                controls.add(key)
                ui.addWeighted(tones, key, if (index == 0) 0 else 3)
            }
            ui.add(body, tones, 4)
        }
        ui.add(body, ui.button("정답 제출", true, pressSound = false) {
            if (input.text.isNotBlank()) submit(input.text.toString())
        }.also(controls::add), 10)
    }

    private fun editAtCursor(input: EditText, value: String) {
        val start = input.selectionStart.coerceAtLeast(0)
        val end = input.selectionEnd.coerceAtLeast(0)
        input.text.replace(minOf(start, end), maxOf(start, end), value)
        input.setSelection(minOf(start, end) + value.length)
        input.requestFocus()
    }

    private fun addTone(input: EditText, mark: Char) {
        val end = input.selectionStart.coerceAtLeast(0)
        if (end == 0 || end != input.selectionEnd) return
        val value = input.text
        var start = end - 1
        while (start > 0 && Character.getType(value[start]) == Character.NON_SPACING_MARK.toInt()) start--
        val base = Normalizer.normalize(value.subSequence(start, end), Normalizer.Form.NFD)
            .filterNot { it in TONE_MARKS }
        if (base.firstOrNull()?.lowercaseChar() !in "aeiouy".toList()) return
        val accented = Normalizer.normalize(base + mark, Normalizer.Form.NFC)
        value.replace(start, end, accented)
        input.setSelection(start + accented.length)
    }

    private fun ordering(body: LinearLayout) {
        order = ui.label("", 18, ui.text, true).apply {
            gravity = Gravity.CENTER_VERTICAL
            minHeight = ui.dp(55)
            background = ui.shape(ui.panel, ui.outline)
            setPadding(ui.dp(10), ui.dp(5), ui.dp(10), ui.dp(5))
        }.also { ui.add(body, it, 8) }
        question.tokens.withIndex().chunked(3).forEach { group ->
            val row = ui.row()
            for ((column, token) in group.withIndex()) {
                val button = ui.button(token.value) {
                    if (token.index !in chosenTokens) chosenTokens.add(token.index)
                    updateOrder()
                }
                tokenButtons.add(button)
                ui.addWeighted(row, button, if (column == 0) 0 else 5)
            }
            ui.add(body, row, 5)
        }
        val actions = ui.row()
        removeToken = ui.button("마지막 삭제") {
            if (chosenTokens.isNotEmpty()) chosenTokens.removeAt(chosenTokens.lastIndex)
            updateOrder()
        }.also { ui.addWeighted(actions, it) }
        submitOrder = ui.button("문장 제출", true, pressSound = false) {
            if (chosenTokens.size == question.tokens.size) submit(orderedText())
        }.also { ui.addWeighted(actions, it, 6) }
        ui.add(body, actions, 8)
        updateOrder()
    }

    private fun orderedText() = chosenTokens.joinToString(" ") { question.tokens[it] }

    private fun updateOrder() {
        order?.text = orderedText().ifBlank { "아래 단어를 순서대로 고르세요." }
        tokenButtons.forEachIndexed { index, button -> button.isEnabled = ready && index !in chosenTokens }
        removeToken?.isEnabled = ready && chosenTokens.isNotEmpty()
        submitOrder?.isEnabled = ready && chosenTokens.size == question.tokens.size
    }

    private fun enableAnswers() {
        controls.forEach { it.isEnabled = ready }
        updateOrder()
    }

    fun resume() {
        if (active || closed) return
        active = true
        if (ready) startTimer()
        else {
            replay?.isEnabled = false
            handler.postDelayed({ readWord() }, 180L)
        }
    }

    fun pause() {
        if (!active) return
        active = false
        readVersion++
        handler.removeCallbacksAndMessages(null)
        audio.stopSpeech()
        captureTime()
        replay?.isEnabled = true
    }

    fun close() {
        pause()
        closed = true
    }

    private fun readWord() {
        if (!active || closed) return
        captureTime()
        ready = false
        enableAnswers()
        replay?.isEnabled = false
        audioStatus?.text = "발음 재생 중"
        audioStatus?.visibility = View.VISIBLE
        renderTime()
        val version = ++readVersion
        val timeout = Runnable {
            audio.stopSpeech()
            finishReading(version, false)
        }
        handler.postDelayed(timeout, 8_000L)
        audio.speak(question.word.audioPath, course) { played ->
            handler.removeCallbacks(timeout)
            finishReading(version, played)
        }
    }

    private fun finishReading(version: Int, played: Boolean) {
        if (!active || closed || version != readVersion) return
        ready = played
        replay?.isEnabled = true
        enableAnswers()
        audioStatus?.text = if (played) "발음 재생 완료" else "재생에 실패했어요. 다시 듣기를 눌러 보세요."
        if (played) startTimer() else renderTime()
    }

    private fun startTimer() {
        deadline = SystemClock.elapsedRealtime() + remainingMs
        running = true
        tick.run()
    }

    private fun captureTime() {
        if (!running) return
        remainingMs = (deadline - SystemClock.elapsedRealtime()).coerceAtLeast(0)
        running = false
        handler.removeCallbacks(tick)
    }

    private fun renderTime() {
        val display = if (ready) "${(remainingMs + 999) / 1_000}초" else "발음이 끝나면 시간이 시작돼요"
        if (timer.text != display) timer.text = display
        gauge.progress = remainingMs.toInt()
    }

    private fun submit(value: String) {
        if (!active || closed || !ready) return
        val timedOut = running && SystemClock.elapsedRealtime() >= deadline
        val correct = QuizFactory.normalizeAnswer(course, value) == QuizFactory.normalizeAnswer(course, question.correct)
        finish(correct && !timedOut, timedOut)
    }

    private fun finish(correct: Boolean, timedOut: Boolean) {
        close()
        onAnswer(question, correct, timedOut)
    }

    private fun recommendedDuration(base: Long): Long {
        if (Build.VERSION.SDK_INT < 29) return base
        val accessibility = activity.getSystemService(AccessibilityManager::class.java)
        return accessibility.getRecommendedTimeoutMillis(
            base.toInt(),
            AccessibilityManager.FLAG_CONTENT_TEXT or AccessibilityManager.FLAG_CONTENT_CONTROLS,
        ).toLong()
    }

    private companion object {
        const val TONE_MARKS = "\u0300\u0301\u0309\u0303\u0323"
        val TONE_NAMES = listOf("후옌", "삭", "호이", "응아", "낭")
    }
}
