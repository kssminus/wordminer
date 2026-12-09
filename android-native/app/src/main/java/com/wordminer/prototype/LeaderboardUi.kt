package com.wordminer.prototype

import android.app.Dialog
import android.content.Context
import android.content.res.Configuration
import android.text.InputFilter
import android.text.InputType
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONException
import java.io.IOException
import java.lang.ref.WeakReference

/** The host owns show/close and forwards configuration changes. No campaign state is changed. */
internal class LeaderboardUi(context: Context, private val ui: NativeUi) : AutoCloseable {
    private val client = LeaderboardClient.get(context)
    private var dialog: Dialog? = null
    private var body: LinearLayout? = null
    private var authFields: AuthFields? = null
    private var closed = false
    private var requestId = 0L
    private var completion: ((Result<Any?>) -> Unit)? = null

    private var course = Course.ENGLISH
    private var screen = Screen.HOME
    private var sessionChecked = false
    private var account: LeaderboardAccount? = null
    private var rows: List<LeaderboardRow>? = null
    private var rankNotice: String? = null
    private var notice: String? = null
    private var busyLabel: String? = null
    private var attempt: LeaderboardAttempt? = null
    private val answers = mutableListOf<Int>()
    private var score: LeaderboardScore? = null

    val isShowing: Boolean get() = dialog?.isShowing == true

    /** Accepts the local campaign key to select the initial tab, but never updates that campaign. */
    fun show(initialCourse: String) {
        if (closed || isShowing) return
        course = Course.entries.firstOrNull { it.key == initialCourse } ?: Course.ENGLISH
        dialog = ui.dialog("온라인 랭킹", ::dismiss, celebrate = false) { panel ->
            panel.isFocusableInTouchMode = true
            body = panel
        }.apply {
            window?.let {
                it.setSoftInputMode(it.attributes.softInputMode or WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN)
            }
            setOnDismissListener { dismissed ->
                if (dialog === dismissed) dismiss()
            }
        }
        if (client.isConfigured) loadRank(checkSession = true) else render()
    }

    fun onConfigurationChanged(configuration: Configuration) {
        dialog?.let { ui.fitDialog(it, configuration) }
    }

    fun dismiss() {
        val previous = dialog
        dialog = null
        clearAuthFields()
        body = null
        completion = null
        requestId++
        busyLabel = null
        screen = Screen.HOME
        sessionChecked = false
        account = null
        rows = null
        rankNotice = null
        notice = null
        attempt = null
        answers.clear()
        score = null
        previous?.dismiss()
    }

    override fun close() {
        closed = true
        dismiss()
    }

    private fun render() {
        val content = body ?: return
        content.removeAllViews()
        if (screen == Screen.LOGIN || screen == Screen.REGISTER) {
            dialog?.window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            dialog?.window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        if (!client.isConfigured) {
            ui.add(content, ui.label(LeaderboardClient.UNCONFIGURED, 14, ui.muted))
            ui.add(content, ui.button("광산으로 돌아가기", primary = true) { dismiss() }, 12)
            return
        }
        busyLabel?.let { message ->
            ui.add(content, ui.label(message, 13, ui.gold).liveNotice(), top = 4)
        }
        notice?.let { message ->
            ui.add(content, ui.label(message, 13, ui.gold).liveNotice(), top = 4)
        }
        val busy = busyLabel != null
        when (screen) {
            Screen.HOME -> renderHome(content, busy)
            Screen.LOGIN, Screen.REGISTER -> renderAuth(content, busy)
            Screen.DELETE -> renderDelete(content, busy)
            Screen.QUIZ -> renderQuiz(content, busy)
            Screen.SCORE -> renderScore(content)
        }
    }

    private fun <T : View> T.liveNotice() = apply {
        accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
    }

    private fun renderHome(content: LinearLayout, busy: Boolean) {
        val rank = ui.card()
        ui.add(rank, ui.label("과정별 순위", 16, ui.gold, true))
        ui.add(rank, ui.label("로그인 없이 순위를 볼 수 있어요.", 12, ui.muted), 4)
        Course.entries.chunked(2).forEach { courses ->
            val row = ui.row()
            courses.forEachIndexed { index, item ->
                val selected = item == course
                ui.addWeighted(row, ui.button(item.label, primary = selected) {
                    if (course != item) {
                        course = item
                        notice = null
                        loadRank()
                    }
                }.apply {
                    isEnabled = !busy
                    isSelected = selected
                }, gap = if (index == 0) 0 else 6)
            }
            ui.add(rank, row, 6)
        }
        ui.add(rank, ui.button("${course.label} 순위 새로고침") {
            notice = null
            loadRank(checkSession = !sessionChecked)
        }.apply { isEnabled = !busy }, 6)
        val loadedRows = rows
        if (loadedRows != null) {
            if (loadedRows.isEmpty()) {
                ui.add(rank, ui.label("아직 등록된 점수가 없어요.", 13, ui.muted), 8)
            } else {
                loadedRows.forEachIndexed { index, result ->
                    ui.add(rank, ui.label("${index + 1}위  ${result.nickname} · ${result.score}점", 13), 5)
                }
            }
        } else if (rankNotice != null) {
            ui.add(rank, ui.label(rankNotice.orEmpty(), 13, ui.muted), 8)
        }

        val profile = ui.card()
        ui.add(profile, ui.label("랭킹 계정", 16, ui.gold, true))
        ui.add(profile, ui.label("랭킹 퀴즈는 온라인 전용이며 광산 진행과는 별개예요.", 12, ui.muted), 4)
        val signedIn = account
        if (signedIn == null) {
            ui.add(profile, ui.label("로그인하면 10문제로 점수를 등록할 수 있어요.", 13), 5)
            val auth = ui.row()
            ui.addWeighted(auth, ui.button("로그인", primary = true) { openAuth(Screen.LOGIN) }.apply { isEnabled = !busy })
            ui.addWeighted(auth, ui.button("가입") { openAuth(Screen.REGISTER) }.apply { isEnabled = !busy }, gap = 6)
            ui.add(profile, auth, 8)
        } else {
            ui.add(profile, ui.label("${signedIn.nickname} 님", 14, ui.green, true), 5)
            ui.add(profile, ui.button("${course.label} 랭킹 퀴즈 시작", primary = true) {
                startQuiz()
            }.apply { isEnabled = !busy }, 8)
            val actions = ui.row()
            ui.addWeighted(actions, ui.button("로그아웃") { signOut() }.apply { isEnabled = !busy })
            ui.addWeighted(actions, ui.button("계정 삭제") {
                screen = Screen.DELETE
                notice = null
                render()
            }.apply { isEnabled = !busy }, gap = 6)
            ui.add(profile, actions, 6)
        }
        // Keep a long public ranking from making the quiz and account controls hard to reach.
        ui.add(content, profile, 6)
        ui.add(content, rank, 8)
    }

    private fun openAuth(target: Screen) {
        clearAuthFields()
        screen = target
        notice = null
        render()
    }

    private fun renderAuth(content: LinearLayout, busy: Boolean) {
        val register = screen == Screen.REGISTER
        ui.add(content, ui.label(if (register) "랭킹 계정 가입" else "랭킹 계정 로그인", 17, ui.gold, true))
        if (register) {
            ui.add(content, ui.label("닉네임과 퀴즈 점수는 공개 순위에 표시돼요.", 12, ui.muted), 5)
            ui.add(content, ui.label("닉네임은 한글·영문·숫자·밑줄로 2~20자, 비밀번호는 8자 이상(최대 72바이트)이 필요해요.", 12, ui.muted), 5)
        }
        // Keep the actual fields across redraws rather than copying their contents into state.
        val (nickname, password, passwordFeedback) = authFields ?: run {
            val name = input(content.context, "닉네임", secret = false)
            val secret = input(content.context, "비밀번호", secret = true)
            name.nextFocusForwardId = secret.id
            val feedback = ui.label("", 12, ui.gold).liveNotice().apply { visibility = View.GONE }
            AuthFields(name, secret, feedback).also { authFields = it }
        }
        nickname.isEnabled = !busy
        password.isEnabled = !busy
        ui.add(content, nickname, 8)
        ui.add(content, password, 8)
        ui.add(content, passwordFeedback, 4)
        val send = {
            if (busyLabel == null && isShowing) {
                val enteredNickname = nickname.text.toString().trim()
                nickname.error = if (enteredNickname.isEmpty()) "닉네임을 입력해 주세요." else null
                val error = passwordValidationMessage(password.text)
                passwordFeedback.text = error.orEmpty()
                passwordFeedback.visibility = if (error == null) View.GONE else View.VISIBLE
                if (enteredNickname.isNotEmpty() && error == null) {
                    val enteredPassword = password.text.toString()
                    password.text.clear()
                    val keyboard = content.context.getSystemService(InputMethodManager::class.java)
                    keyboard?.hideSoftInputFromWindow(password.windowToken, 0)
                    notice = null
                    perform(if (register) "가입하는 중…" else "로그인하는 중…", {
                        authenticate(register, enteredNickname, enteredPassword)
                    }) { result ->
                        result.onSuccess { signedIn ->
                            account = signedIn
                            sessionChecked = true
                            clearAuthFields()
                            screen = Screen.HOME
                            notice = if (signedIn.savedOnDevice) {
                                if (register) "가입과 로그인이 완료됐어요." else "로그인했어요."
                            } else {
                                "로그인했지만 이 기기에 로그인 상태를 저장할 수 없어 앱을 다시 열면 로그인이 필요해요."
                            }
                        }.onFailure { notice = friendly(it) }
                    }
                }
            }
        }
        password.setOnEditorActionListener { _, action, _ ->
            if (action == EditorInfo.IME_ACTION_DONE && !busy) {
                send()
                true
            } else false
        }
        ui.add(content, ui.button(if (register) "가입하기" else "로그인하기", primary = true, action = send)
            .apply { isEnabled = !busy }, 10)
        ui.add(content, ui.button("순위로 돌아가기") { returnHome() }.apply { isEnabled = !busy }, 6)
    }

    private fun input(context: Context, label: String, secret: Boolean): EditText = EditText(context).apply {
        id = View.generateViewId()
        hint = label
        inputType = InputType.TYPE_CLASS_TEXT or if (secret) InputType.TYPE_TEXT_VARIATION_PASSWORD
        else InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        maxLines = 1
        imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or
            if (secret) EditorInfo.IME_ACTION_DONE else EditorInfo.IME_ACTION_NEXT
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        isSaveEnabled = false
        if (!secret) filters = arrayOf(InputFilter.LengthFilter(80))
        textSize = ui.readableTextSize(14)
        setTextColor(ui.text)
        setHintTextColor(ui.muted)
        background = ui.shape(ui.panel, ui.outline)
        setPadding(ui.dp(10), ui.dp(8), ui.dp(10), ui.dp(8))
    }

    private fun renderDelete(content: LinearLayout, busy: Boolean) {
        ui.add(content, ui.label("랭킹 계정을 삭제할까요?", 17, ui.gold, true))
        ui.add(content, ui.label("서버의 랭킹 계정과 점수가 삭제돼요. 삭제 후에는 복구할 수 없지만 이 기기의 광산 진행은 그대로예요.", 14), 8)
        ui.add(content, ui.button("계정과 점수 삭제", primary = true) { removeAccount() }.apply { isEnabled = !busy }, 10)
        ui.add(content, ui.button("취소") { returnHome() }.apply { isEnabled = !busy }, 6)
    }

    private fun renderQuiz(content: LinearLayout, busy: Boolean) {
        val active = attempt ?: return
        if (answers.size < active.questions.size) {
            val position = answers.size
            val question = active.questions[position]
            ui.add(content, ui.label("${course.label} 랭킹 퀴즈 · ${position + 1}/${active.questions.size}", 14, ui.gold, true))
            ui.add(content, ui.label(question.prompt, 18, ui.text, true).liveNotice(), 8)
            question.options.forEachIndexed { option, text ->
                ui.add(content, ui.button(text) {
                    if (answers.size == position) {
                        answers.add(option)
                        content.scrollParentToTop()
                        render()
                    }
                }, 6)
            }
            if (position > 0) {
                ui.add(content, ui.button("이전 문제") {
                    if (answers.size == position) {
                        answers.removeAt(position - 1)
                        content.scrollParentToTop()
                        render()
                    }
                }, 10)
            }
        } else {
            ui.add(content, ui.label("${active.questions.size}문제에 답했어요.", 17, ui.gold, true))
            ui.add(content, ui.label("답안을 제출하면 서버에서 채점하고 순위에 반영해요.", 13, ui.muted), 5)
            ui.add(content, ui.button("답안 제출", primary = true) { submitQuiz() }.apply { isEnabled = !busy }, 8)
            ui.add(content, ui.button("마지막 문제 다시 보기") {
                answers.removeAt(answers.lastIndex)
                notice = null
                content.scrollParentToTop()
                render()
            }.apply { isEnabled = !busy }, 6)
        }
        ui.add(content, ui.button("제출하지 않고 나가기") { returnHome(refresh = true) }.apply { isEnabled = !busy }, 8)
    }

    private fun renderScore(content: LinearLayout) {
        val result = score ?: return
        ui.add(content, ui.label("${course.label} 랭킹 퀴즈 결과", 16, ui.gold, true))
        ui.add(content, ui.label("${result.score} / ${result.total}점", 24, ui.green, true).liveNotice(), 8)
        ui.add(content, ui.button("순위 확인", primary = true) { returnHome(refresh = true) }, 12)
    }

    private fun loadRank(checkSession: Boolean = false) {
        val selectedCourse = course.key
        rows = null
        rankNotice = null
        perform("${course.label} 순위를 불러오는 중…", {
            val restored = if (checkSession) runCatching { me() } else null
            val ranking = runCatching { rank(selectedCourse) }
            restored to ranking
        }) { result ->
            result.onSuccess { (restored, ranking) ->
                restored?.onSuccess { signedIn ->
                    sessionChecked = true
                    account = signedIn
                }?.onFailure { notice = friendly(it) }
                ranking.onSuccess { rows = it }.onFailure { rankNotice = friendly(it) }
            }.onFailure { rankNotice = friendly(it) }
        }
    }

    private fun signOut() {
        notice = null
        perform("로그아웃하는 중…", { logout() }) { result ->
            account = null
            sessionChecked = true
            notice = if (result.isSuccess || (result.exceptionOrNull() as? LeaderboardError)?.sessionExpired == true) {
                "로그아웃했어요."
            } else {
                "이 기기의 로그인을 종료했지만 서버에서 로그아웃됐는지는 확인하지 못했어요."
            }
        }
    }

    private fun removeAccount() {
        val selectedCourse = course.key
        notice = null
        perform("계정을 삭제하는 중…", {
            deleteAccount()
            runCatching { rank(selectedCourse) }
        }) { result ->
            result.onSuccess { ranking ->
                account = null
                sessionChecked = true
                screen = Screen.HOME
                rows = ranking.getOrNull()
                rankNotice = ranking.exceptionOrNull()?.let(::friendly)
                notice = "랭킹 계정을 삭제했어요."
            }.onFailure { handleAuthenticatedError(it) }
        }
    }

    private fun startQuiz() {
        val selectedCourse = course.key
        notice = null
        perform("랭킹 퀴즈를 준비하는 중…", { start(selectedCourse) }) { result ->
            result.onSuccess { active ->
                attempt = active
                answers.clear()
                screen = Screen.QUIZ
                body?.scrollParentToTop()
            }.onFailure { handleAuthenticatedError(it) }
        }
    }

    private fun submitQuiz() {
        val id = attempt?.id ?: return
        val submittedAnswers = answers.toList()
        notice = null
        perform("서버에서 채점하는 중…", { submit(id, submittedAnswers) }) { result ->
            result.onSuccess { graded ->
                score = graded
                attempt = null
                answers.clear()
                screen = Screen.SCORE
                body?.scrollParentToTop()
            }.onFailure { handleAuthenticatedError(it) }
        }
    }

    private fun handleAuthenticatedError(error: Throwable) {
        if ((error as? LeaderboardError)?.sessionExpired == true) {
            account = null
            sessionChecked = true
            screen = Screen.HOME
            attempt = null
            answers.clear()
        }
        notice = friendly(error)
    }

    private fun returnHome(refresh: Boolean = false) {
        clearAuthFields()
        attempt = null
        answers.clear()
        score = null
        notice = null
        screen = Screen.HOME
        body?.scrollParentToTop()
        if (refresh) loadRank() else render()
    }

    private fun clearAuthFields() {
        authFields?.password?.text?.clear()
        authFields = null
    }

    private fun LinearLayout.scrollParentToTop() {
        (parent as? View)?.scrollTo(0, 0)
    }

    private fun <T> perform(label: String, work: LeaderboardClient.() -> T, done: (Result<T>) -> Unit) {
        if (busyLabel != null || !isShowing) return
        val id = ++requestId
        busyLabel = label
        @Suppress("UNCHECKED_CAST")
        val erased = { outcome: Result<Any?> -> done(outcome as Result<T>) }
        completion = erased
        render()
        val target = WeakReference(this)
        // The executor holds only inputs and a weak UI reference, even if the activity is destroyed.
        client.execute(work) { outcome -> target.get()?.complete(id, outcome) }
    }

    private fun complete(id: Long, outcome: Result<Any?>) {
        if (id != requestId || !isShowing) return
        val callback = completion
        completion = null
        busyLabel = null
        callback?.invoke(outcome)
        render()
    }

    private fun friendly(error: Throwable): String = when (error) {
        is LeaderboardError -> error.friendlyMessage
        is JSONException -> "서버 응답을 읽을 수 없어요. 잠시 후 다시 시도해 주세요."
        is IOException -> "랭킹 서버에 연결하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요."
        else -> "온라인 랭킹을 처리하지 못했어요. 잠시 후 다시 시도해 주세요."
    }

    private data class AuthFields(val nickname: EditText, val password: EditText, val passwordFeedback: TextView)

    private enum class Screen { HOME, LOGIN, REGISTER, DELETE, QUIZ, SCORE }
}

/** Match the server's well-formed Unicode, code-point and UTF-8 limits without copying the password. */
private fun passwordValidationMessage(password: CharSequence): String? {
    if (password.isEmpty()) return "비밀번호를 입력해 주세요."
    var index = 0
    var codePoints = 0
    var utf8Bytes = 0
    while (index < password.length) {
        val char = password[index++]
        utf8Bytes += when {
            char == '\u0000' -> return "비밀번호에 널 문자(U+0000)를 넣을 수 없어요."
            Character.isHighSurrogate(char) -> {
                if (index == password.length || !Character.isLowSurrogate(password[index])) {
                    return "비밀번호에 올바르지 않은 유니코드 문자가 있어요."
                }
                index++
                4
            }
            Character.isLowSurrogate(char) -> return "비밀번호에 올바르지 않은 유니코드 문자가 있어요."
            char.code <= 0x7F -> 1
            char.code <= 0x7FF -> 2
            else -> 3
        }
        if (utf8Bytes > 72) return "비밀번호는 UTF-8 기준 72바이트 이하여야 해요. 한글이나 이모지는 여러 바이트를 써요."
        codePoints++
    }
    return if (codePoints < 8) "비밀번호를 8자 이상 입력해 주세요." else null
}
