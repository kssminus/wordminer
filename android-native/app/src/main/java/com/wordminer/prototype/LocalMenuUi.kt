package com.wordminer.prototype

import android.app.Activity
import android.content.res.Configuration
import android.text.InputFilter
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch

internal class LocalMenuUi(private val activity: Activity, private val ui: NativeUi) {
    fun main(
        profiles: List<LocalProfileSummary>,
        onNew: () -> Unit,
        onOptions: () -> Unit,
        onResume: (String) -> Unit,
    ): FrameLayout {
        val body = ui.column()
        ui.add(body, ui.label("WordMiner", 25, ui.gold, true).heading())
        ui.add(body, ui.label("광석을 캐고 단어를 익혀요.", 14, ui.muted), 3)
        ui.add(body, ui.button("새 게임", primary = true, action = onNew), 16)
        ui.add(body, ui.button("옵션", action = onOptions), 8)
        ui.add(body, ui.label("저장된 게임", 16, ui.gold, true).heading(), 18)
        if (profiles.isEmpty()) {
            ui.add(body, ui.label("아직 저장된 게임이 없어요.", 13, ui.muted), 5)
        }
        for ((profile, level) in profiles) {
            val card = ui.card()
            ui.add(card, ui.label(profile.name, 17, ui.text, true))
            if (level == null) {
                ui.add(card, ui.label("${profile.course.label} · 저장 데이터를 읽을 수 없어요.", 13, ui.muted), 4)
            } else {
                ui.add(card, ui.button("이어서 하기 · 레벨 $level · ${profile.course.label}") { onResume(profile.id) }.apply {
                    contentDescription = "${profile.name}, 이어서 하기 · 레벨 $level · ${profile.course.label}"
                }, 6)
            }
            ui.add(body, card, 8)
        }
        val scroll = ScrollView(activity).apply {
            addView(body, ViewGroup.LayoutParams(-1, -2))
        }
        return FrameLayout(activity).apply {
            addView(scroll, FrameLayout.LayoutParams(-1, -1, Gravity.TOP or Gravity.CENTER_HORIZONTAL))
            fit(this, activity.resources.configuration)
        }
    }

    fun fit(view: FrameLayout, configuration: Configuration) {
        val scroll = view.getChildAt(0)
        scroll.layoutParams = (scroll.layoutParams as FrameLayout.LayoutParams).apply {
            width = if (configuration.screenWidthDp > 600) ui.dp(576) else -1
        }
    }

    fun courses(body: LinearLayout, courses: List<Course>, onSelect: (Course) -> Unit) {
        ui.add(body, ui.label("이 게임에서 학습할 언어를 선택하세요. 시작하면 바꿀 수 없어요.", 14, ui.muted))
        for (course in courses) {
            ui.add(body, ui.button(course.label) { onSelect(course) }, 8)
        }
    }

    fun nickname(body: LinearLayout, course: Course, onCreate: (String) -> String?) {
        ui.add(body, ui.label("별명은 선택이에요. 비워 두면 ${course.label} 1과 같은 이름을 자동으로 붙여요.", 14, ui.muted))
        val input = EditText(activity).apply {
            hint = "별명 (선택)"
            setTextColor(ui.text)
            setHintTextColor(ui.muted)
            textSize = ui.readableTextSize(16)
            setSingleLine(true)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
            filters = arrayOf(InputFilter.LengthFilter(LocalProfileRepository.NAME_LIMIT))
            imeOptions = EditorInfo.IME_ACTION_DONE
        }
        body.isFocusableInTouchMode = true
        body.requestFocus()
        ui.add(body, input, 8)
        val notice = ui.label("", 13, ui.gold).apply {
            visibility = View.GONE
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        ui.add(body, notice, 4)
        val start = {
            onCreate(input.text.toString())?.let {
                notice.text = it
                notice.visibility = View.VISIBLE
            }
        }
        input.setOnEditorActionListener { _, action, _ ->
            if (action != EditorInfo.IME_ACTION_DONE) return@setOnEditorActionListener false
            start()
            true
        }
        ui.add(body, ui.button("게임 시작", primary = true) { start() }, 12)
    }

    fun options(
        body: LinearLayout,
        effectsEnabled: Boolean,
        profiles: List<LocalProfileSummary>,
        onToggleEffects: (Boolean) -> Unit,
        onReset: (LocalProfile) -> Unit,
    ) {
        val effects = ui.card()
        ui.add(effects, ui.label("효과음", 16, ui.gold, true).heading())
        ui.add(effects, ui.label("효과음을 꺼도 단어와 예문 발음은 들을 수 있어요.", 13, ui.muted), 4)
        val toggle = Switch(activity).apply {
            text = "효과음"
            textSize = ui.readableTextSize(14)
            setTextColor(ui.text)
            minHeight = ui.dp(48)
            isSoundEffectsEnabled = false
            isChecked = effectsEnabled
            setOnCheckedChangeListener { _, enabled -> onToggleEffects(enabled) }
        }
        ui.add(effects, toggle, 6)
        ui.add(body, effects)

        ui.add(body, ui.label("프로필 진행 초기화", 16, ui.gold, true).heading(), 14)
        if (profiles.isEmpty()) ui.add(body, ui.label("아직 저장된 게임이 없어요.", 13, ui.muted), 5)
        for ((profile, level) in profiles) {
            val progress = level?.let { "레벨 $it" } ?: "저장 데이터 손상"
            val card = ui.card()
            ui.add(card, ui.label(profile.name, 16, ui.text, true))
            ui.add(card, ui.label("${profile.course.label} · $progress", 13, ui.muted), 3)
            ui.add(card, ui.button("진행 초기화") { onReset(profile) }.apply {
                contentDescription = "${profile.name}, 진행 초기화"
            }, 6)
            ui.add(body, card, 8)
        }
    }

    fun reset(body: LinearLayout, profile: LocalProfile, onConfirm: () -> Unit, onCancel: () -> Unit) {
        ui.add(body, ui.label("${profile.name} · ${profile.course.label}", 17, ui.gold, true))
        ui.add(body, ui.label("이 프로필의 광산 진행과 학습 기록을 지우고 레벨 1부터 시작해요. 별명과 언어, 다른 프로필은 그대로예요.", 14), 8)
        ui.add(body, ui.button("취소", primary = true, action = onCancel), 12)
        ui.add(body, ui.button("이 프로필 초기화", action = onConfirm), 8)
    }

    private fun View.heading() = apply {
        if (android.os.Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
    }
}
