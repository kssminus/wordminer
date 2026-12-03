package com.wordminer.prototype

import android.app.Activity
import android.app.Dialog
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.util.AtomicFile
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.EditText
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.File

class MainActivity : Activity() {
    private lateinit var content: Content
    private lateinit var game: Game
    private lateinit var ui: NativeUi
    private lateinit var audio: GameAudio
    private lateinit var world: LinearLayout
    private lateinit var hud: LinearLayout
    private lateinit var menu: LinearLayout
    private lateinit var feedback: LinearLayout
    private lateinit var rail: ScrollView
    private lateinit var railContent: LinearLayout
    private lateinit var board: MineView
    private lateinit var location: TextView
    private lateinit var progress: TextView
    private lateinit var experience: TextView
    private lateinit var experienceBar: ProgressBar
    private lateinit var equipment: TextView
    private lateinit var status: TextView
    private lateinit var courseButton: TextView
    private var dialog: Dialog? = null
    private var quiz: QuizScreen? = null
    private val walkHandler = Handler(Looper.getMainLooper())
    private val pendingSteps = ArrayDeque<Cell>()
    private val nextStep = Runnable { advanceWalk() }
    private val savePosition = Runnable { persist() }
    private val preferences by lazy { getSharedPreferences("wordminer", MODE_PRIVATE) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ui = NativeUi(this)
        content = try {
            ContentLoader.load(assets)
        } catch (error: Exception) {
            Log.e(TAG, "Campaign assets could not be loaded", error)
            setContentView(ui.label("단어장과 광산 데이터를 불러오지 못했어요. 앱을 다시 설치해 주세요.").apply {
                gravity = Gravity.CENTER
                setBackgroundColor(ui.background)
            })
            return
        }
        audio = GameAudio(this)
        ui.onButtonPressed = audio::button
        val course = Course.entries.firstOrNull { it.key == preferences.getString("course", null) }
            ?: Course.VIETNAMESE
        game = restore(course)
        createWorld()
        refresh()
    }

    private fun createWorld() {
        world = ui.column().apply {
            setBackgroundColor(ui.background)
            setPadding(ui.dp(12), ui.dp(8), ui.dp(12), ui.dp(8))
        }
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.statusBarColor = android.graphics.Color.TRANSPARENT
            window.navigationBarColor = android.graphics.Color.TRANSPARENT
            world.setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(bars.left + ui.dp(12), bars.top + ui.dp(8), bars.right + ui.dp(12), bars.bottom + ui.dp(8))
                insets
            }
        }
        hud = ui.column()
        val header = ui.row()
        val headings = ui.column()
        location = ui.label("", 24, ui.gold, true)
        progress = ui.label("", 13, ui.muted)
        ui.add(headings, location)
        ui.add(headings, progress)
        ui.addWeighted(header, headings)
        courseButton = ui.button("과정") { showCourses() }
        header.addView(courseButton, LinearLayout.LayoutParams(ui.dp(100), -2))
        ui.add(hud, header)

        experience = ui.label("", 13, ui.muted)
        experienceBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        ui.add(hud, experience, 5)
        ui.add(hud, experienceBar, 2)

        equipment = ui.label("", 13, ui.text, true)
        ui.add(hud, equipment, 6)
        menu = ui.row().apply {
            addView(ui.button("광산 지도") { showMap() })
            addView(ui.button("가방") { showBag() })
            addView(ui.button("단어장") { showJournal() })
        }
        ui.add(hud, menu, 6)

        board = MineView(this).apply {
            background = ui.shape(ui.panel, radius = 12)
            clipToOutline = true
            game = this@MainActivity.game
            onTileTap = ::walkTo
        }
        feedback = ui.column()
        status = ui.label("", 13, ui.text).apply {
            minLines = 2
            gravity = Gravity.CENTER_VERTICAL
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        ui.add(feedback, status)
        ui.add(feedback, ui.label("바닥을 눌러 이동 · 빛나는 광맥을 눌러 채광", 12, ui.muted), 3)

        railContent = ui.column()
        rail = ScrollView(this).apply { addView(railContent) }
        arrangeWorld(resources.configuration)
        setContentView(world)
        world.requestApplyInsets()
    }

    private fun arrangeWorld(configuration: Configuration) {
        val wide = configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        (hud.parent as? ViewGroup)?.removeView(hud)
        (feedback.parent as? ViewGroup)?.removeView(feedback)
        world.removeAllViews()
        world.orientation = if (wide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
        menu.orientation = if (wide) LinearLayout.VERTICAL else LinearLayout.HORIZONTAL
        for (index in 0 until menu.childCount) {
            menu.getChildAt(index).layoutParams = if (wide) {
                LinearLayout.LayoutParams(-1, -2).apply { topMargin = if (index == 0) 0 else ui.dp(6) }
            } else {
                LinearLayout.LayoutParams(0, -2, 1f).apply { marginStart = if (index == 0) 0 else ui.dp(6) }
            }
        }
        if (wide) {
            world.addView(board, LinearLayout.LayoutParams(0, -1, 1f))
            ui.add(railContent, hud)
            ui.add(railContent, feedback, 10)
            val railWidth = (configuration.screenWidthDp / 3).coerceIn(160, 250)
            world.addView(rail, LinearLayout.LayoutParams(ui.dp(railWidth), -1).apply { marginStart = ui.dp(10) })
        } else {
            ui.add(world, hud)
            world.addView(board, LinearLayout.LayoutParams(-1, 0, 1f).apply { topMargin = ui.dp(8) })
            ui.add(world, feedback, 4)
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (::world.isInitialized) {
            arrangeWorld(newConfig)
            world.requestApplyInsets()
        }
        dialog?.let { ui.fitDialog(it, newConfig) }
        quiz?.layoutChoices(newConfig)
    }

    private fun walkTo(target: Cell) {
        if (dialog?.isShowing == true) return
        stopWalking()
        val route = game.routeTo(target)
        if (route == null) {
            val notice = if (game.isSeen(target)) "그곳까지 이어진 길이 없어요." else "가까운 바닥부터 눌러 길을 밝혀 보세요."
            refresh(notice = notice)
            return
        }
        pendingSteps.addAll(route)
        board.destination = target
        advanceWalk()
    }

    private fun advanceWalk() {
        val target = pendingSteps.removeFirstOrNull()
        if (target == null || dialog?.isShowing == true) {
            stopWalking()
            return
        }
        when (act(target)) {
            Action.MOVED -> walkHandler.postDelayed(nextStep, game.stepMillis)
            Action.HIT -> {
                pendingSteps.addFirst(target)
                walkHandler.postDelayed(nextStep, MINING_SWING_MILLIS)
            }
            else -> stopWalking()
        }
    }

    private fun stopWalking() {
        walkHandler.removeCallbacks(nextStep)
        pendingSteps.clear()
        if (::board.isInitialized) board.destination = null
    }

    private fun act(target: Cell): Action {
        val action = game.tap(target)
        when (action) {
            Action.NONE -> Unit
            Action.MOVED -> {
                walkHandler.removeCallbacks(savePosition)
                walkHandler.postDelayed(savePosition, 350)
            }
            else -> persist()
        }
        refresh(action, target)
        audio.effect(action, game.mineIndex != null)
        when (action) {
            Action.SHOP -> showShop()
            Action.QUIZ -> showQuestion()
            else -> Unit
        }
        return action
    }

    private fun refresh(action: Action = Action.NONE, target: Cell? = null, notice: String? = null) {
        location.text = game.locationName
        progress.text = if (game.complete) "${game.levelCount}개 레벨 완료" else "레벨 ${game.studyLevel} / ${game.levelCount}"
        val xp = game.levelProgress
        experience.text = experienceLabel(xp)
        experienceBar.max = xp.required
        experienceBar.progress = xp.earned
        courseButton.text = "${game.course.label} ▾"
        equipment.text = "${game.coins} G   ·   곡괭이 ${game.toolGrade}   ·   부츠 ${game.bootGrade}" +
            (game.mineIndex?.let { "   ·   광맥 ${game.remainingOres}" } ?: "")
        status.text = notice ?: game.message
        board.update(action, target)
    }

    private fun experienceLabel(xp: LevelProgress = game.levelProgress) = "경험치 ${xp.earned} / ${xp.required} XP"

    private fun saveFile(course: Course): AtomicFile = AtomicFile(File(filesDir, "campaign-${course.key}.json"))

    private fun restore(course: Course): Game {
        val saved = runCatching { saveFile(course).readFully().toString(Charsets.UTF_8) }.getOrNull()
        return Game(content, course, saved)
    }

    private fun persist() {
        walkHandler.removeCallbacks(savePosition)
        val file = saveFile(game.course)
        val data = game.save().toByteArray(Charsets.UTF_8)
        var stream: java.io.FileOutputStream? = null
        try {
            stream = file.startWrite()
            stream.write(data)
            file.finishWrite(stream)
        } catch (error: java.io.IOException) {
            stream?.let(file::failWrite)
            Log.w(TAG, "Campaign could not be saved", error)
        }
    }

    private fun selectCourse(course: Course) {
        closeDialog()
        if (game.course == course) return
        persist()
        preferences.edit().putString("course", course.key).apply()
        game = restore(course)
        board.game = game
        refresh()
    }

    private fun showCourses() = present("학습 과정") { body ->
        for (course in Course.entries) {
            val suffix = if (course == game.course) "  ·  학습 중" else ""
            ui.add(body, ui.button(course.label + suffix, course == game.course) { selectCourse(course) }, 6)
        }
    }

    private fun showMap() = present("${game.village.name} 광산 지도") { body ->
        ui.add(body, ui.label("마을 ${game.villageIndex + 1} / ${game.villages.size}", 14, ui.muted))
        for (index in game.villageMineIndices) {
            val mine = game.mines[index]
            val state = game.mineStatus(index)
            val card = ui.card()
            val label = when (state) {
                MineStatus.LOCKED -> "잠김"
                MineStatus.OPEN -> "입장 가능"
                MineStatus.CLEARED -> "완료"
            }
            ui.add(card, ui.label("${index + 1}  ${mine.name} · $label", 16, if (state == MineStatus.LOCKED) ui.muted else ui.gold, true))
            val first = game.firstLevelInMine(index)
            val topic = if (game.course == Course.VIETNAMESE) "  ·  ${mine.vietnameseTopic}" else ""
            ui.add(card, ui.label("레벨 $first–${first + mine.veinTargets.size - 1}$topic", 14, ui.muted), 3)
            ui.add(body, card, 6)
        }
        if (game.mineIndex == null) {
            game.previousVillageGate?.let { gate ->
                ui.add(body, ui.button("이전 마을 · ${game.villages[game.villageIndex - 1].name}") {
                    closeDialog()
                    walkTo(gate)
                }, 8)
            }
            game.nextVillageGate?.let { gate ->
                val label = if (game.canTravelEast) "다음 마을 · ${game.villages[game.villageIndex + 1].name}" else "다음 마을 · 잠김"
                ui.add(body, ui.button(label, game.canTravelEast) {
                    closeDialog()
                    walkTo(gate)
                }.apply { isEnabled = game.canTravelEast }, 8)
            }
        }
        ui.add(body, ui.button("닫기") { closeDialog() }, 12)
    }

    private fun showBag() = present("가방") { body ->
        bagContents(body)
        val shop = if (game.mineIndex == null) listOf(
            game.position,
            game.position.offset(-1, 0),
            game.position.offset(1, 0),
            game.position.offset(0, -1),
            game.position.offset(0, 1),
        ).firstOrNull { game.tileAt(it) == 'H' } else null
        if (shop != null) ui.add(body, ui.button("상점 열기", true) {
            closeDialog()
            act(shop)
        }, 12)
        else ui.add(body, ui.label("광석은 마을 상점에서 골드로 바꿀 수 있어요.", 14, ui.muted), 12)
        ui.add(body, ui.button("닫기") { closeDialog() }, 12)
    }

    private fun bagContents(body: LinearLayout) {
        val held = game.bag.filterValues { it > 0 }
        if (held.isEmpty()) ui.add(body, ui.label("가방에 광석이 없어요.", 14, ui.muted))
        for ((tile, count) in held) {
            val ore = content.ores.getValue(tile)
            ui.add(body, ui.label("${ore.name} × $count  ·  ${ore.value * count} G"), 5)
        }
    }

    private fun showShop() = present("마을 상점") { body ->
        ui.add(body, ui.label("보유 골드   ${game.coins} G", 18, ui.gold, true))
        val oreCard = ui.card()
        bagContents(oreCard)
        val canSell = game.bag.values.any { it > 0 }
        val sell = ui.button("광석 모두 판매", canSell) { shopTransaction { game.sellOre() } }
        sell.isEnabled = canSell
        ui.add(oreCard, sell, 8)
        ui.add(body, oreCard, 8)
        gearCard(body, "곡괭이", content.pickaxes, game.toolGrade, game.canUpgradePickaxe(), game::upgradePickaxe)
        gearCard(body, "부츠", content.boots, game.bootGrade, game.canUpgradeBoot(), game::upgradeBoot)
        ui.add(body, ui.button("상점 나가기") { closeDialog() }, 10)
    }

    private fun gearCard(
        body: LinearLayout,
        title: String,
        items: List<Gear>,
        grade: Int,
        canBuy: Boolean,
        buy: () -> Boolean,
    ) {
        val card = ui.card()
        ui.add(card, ui.label("$title · ${items[grade - 1].name}", 16, ui.text, true))
        val next = items.getOrNull(grade)
        if (next != null) {
            val requirement = if (next.requiresTool > game.toolGrade) "곡괭이 ${next.requiresTool}단계 필요" else ""
            if (requirement.isNotEmpty()) ui.add(card, ui.label(requirement, 13, ui.muted), 4)
            ui.add(card, ui.button("${next.name} 구매 · ${next.price} G", canBuy) {
                shopTransaction(buy)
            }.apply { isEnabled = canBuy }, 7)
        } else ui.add(card, ui.label("최고 단계", 14, ui.muted), 4)
        ui.add(body, card, 8)
    }

    private fun shopTransaction(change: () -> Boolean) {
        if (!change()) return
        persist()
        refresh()
        audio.reward()
        showShop()
    }

    private fun showJournal(requestedLevel: Int = game.studyLevel): Unit = present("${game.course.label} 단어장") { body ->
        val unlocked = game.studyLevel
        val level = requestedLevel.coerceIn(1, unlocked)
        val nav = ui.row()
        ui.addWeighted(nav, ui.button("이전") { showJournal(level - 1) }.apply { isEnabled = level > 1 })
        ui.addWeighted(nav, ui.label("레벨 $level / $unlocked", 15, ui.gold, true).apply { gravity = Gravity.CENTER }, 6, 1.35f)
        ui.addWeighted(nav, ui.button("다음") { showJournal(level + 1) }.apply { isEnabled = level < unlocked }, 6)
        ui.add(body, nav)
        if (unlocked > 5) {
            val jump = ui.row()
            val input = EditText(this).apply {
                hint = "레벨 번호"
                inputType = InputType.TYPE_CLASS_NUMBER
                setSingleLine(true)
                setTextColor(ui.text)
                setHintTextColor(ui.muted)
            }
            ui.addWeighted(jump, input)
            jump.addView(ui.button("이동") {
                val requested = input.text.toString().toIntOrNull()
                if (requested != null && requested in 1..unlocked) showJournal(requested)
                else input.error = "열린 레벨은 1~${unlocked}이에요."
            })
            ui.add(body, jump, 6)
        }
        if (game.course == Course.VIETNAMESE) {
            ui.add(body, ui.button("베트남어 6성조 듣기") { showToneSamples(level) }, 12)
        }
        for (word in game.unlockedLesson(level)) {
            val stats = game.stats(word.id)
            val card = wordCard(word)
            val detail = if (stats.attempts > 0) "정답 ${stats.correct} / ${stats.attempts}" else "풀이 기록 없음"
            ui.add(card, ui.label(detail, 13, ui.muted), 7)
            ui.add(body, card, 8)
        }
    }

    private fun showToneSamples(previousLevel: Int): Unit = present("베트남어 6성조") { body ->
        for (sample in content.toneSamples) {
            val row = ui.row()
            val tone = sample.toneLabels.firstOrNull()?.name ?: sample.meaning
            ui.addWeighted(row, ui.label("${sample.text}  ·  $tone", 18, ui.text, true))
            row.addView(ui.button("듣기") { playWord(sample) })
            ui.add(body, row, 5)
        }
        ui.add(body, ui.button("단어장 돌아가기") { showJournal(previousLevel) }, 10)
    }

    private fun wordCard(word: Word): LinearLayout {
        val card = ui.card()
        val top = ui.row()
        ui.addWeighted(top, ui.label(word.text, 24, ui.gold, true))
        if (word.audioPath != null) top.addView(ui.button("발음 듣기") { playWord(word) })
        ui.add(card, top)
        val meaning = if (word.pos.isBlank()) word.meaning else "${word.pos}  ·  ${word.meaning}"
        ui.add(card, ui.label(meaning, 17, ui.text, true), 4)
        if (word.toneLabels.isNotEmpty()) {
            ui.add(card, ui.label(word.toneLabels.joinToString("   ") { "${it.syllable}  ${it.name}" }, 14, ui.gold), 5)
        }
        if (word.example.isNotBlank()) {
            val example = ui.row()
            ui.addWeighted(example, ui.label(word.example, 16))
            example.addView(ui.button("예문 듣기") {
                val course = game.course
                val recorded = word.exampleAudioPath
                if (recorded != null) {
                    audio.speak(recorded) { played ->
                        if (!played) Toast.makeText(this, "예문을 재생할 수 없어요.", Toast.LENGTH_SHORT).show()
                    }
                } else {
                    audio.speakExample(word.example, course) { played ->
                        if (!played) Toast.makeText(this, "기기의 텍스트 음성 변환 설정에서 ${course.label} 음성을 확인해 주세요.", Toast.LENGTH_LONG).show()
                    }
                }
            }, LinearLayout.LayoutParams(-2, -2).apply { marginStart = ui.dp(8) })
            ui.add(card, example, 8)
        }
        if (word.translation.isNotBlank()) ui.add(card, ui.label(word.translation, 14, ui.muted), 3)
        if (word.usage.isNotBlank()) ui.add(card, ui.label(word.usage, 14, ui.muted), 8)
        return card
    }

    private fun playWord(word: Word) = audio.speak(word.audioPath) { played ->
        if (!played) Toast.makeText(this, "발음을 재생할 수 없어요.", Toast.LENGTH_SHORT).show()
    }

    private fun showQuestion() {
        val round = game.round ?: return
        val index = game.questionIndex
        val word = round.plan[index]
        val question = QuizFactory.create(content, game.course, word, round.level, round.ordinal, index, kotlin.random.Random.nextInt())
        val title = if (round.bonus) "추가 채광" else "광맥 채광"
        var screen: QuizScreen? = null
        present("$title · ${index + 1}/${round.plan.size}", ::cancelRound) { body ->
            if (index == 0 && !round.bonus) {
                ui.add(body, ui.label("${round.plan.size}문제를 모두 맞히면 광석을 얻어요.", 13, ui.muted), 0)
            }
            screen = QuizScreen(this, ui, audio, game.course, question, { dialog?.cancel() }, ::resolveQuestion)
                .also { it.build(body) }
        }
        quiz = checkNotNull(screen)
        quiz?.resume()
    }

    private fun resolveQuestion(question: Question, correct: Boolean, timedOut: Boolean) {
        val retryTile = game.currentVein?.takeUnless { game.round?.bonus == true }
        closeDialog()
        val previousLevel = game.studyLevel
        val result = game.answer(correct)
        audio.answer(correct, awardedOre = result == AnswerResult.BONUS_OFFER || result == AnswerResult.FINISHED)
        persist()
        refresh()
        when (result) {
            AnswerResult.NEXT -> showQuestion()
            AnswerResult.FAILED -> showCorrection(question, timedOut, retryTile)
            AnswerResult.BONUS_OFFER -> {
                if (game.studyLevel > previousLevel) showLevelUp(game.studyLevel, 0, celebrate = true)
                else showBonus()
            }
            AnswerResult.FINISHED -> completeIfReady()
        }
    }

    private fun showCorrection(question: Question, timedOut: Boolean, retryTile: Cell?) =
        present(if (timedOut) "채광 실패 · 시간 초과" else "채광 실패 · 오답", ::completeIfReady) { body ->
            ui.add(body, ui.label(if (retryTile == null) "기본 광석은 가방에 있어요." else "광석을 얻으려면 모든 문제를 맞혀야 해요."))
            ui.add(body, ui.label("정답  ${question.correct}", 17, ui.green, true), 7)
            if (question.explanation.isNotBlank()) ui.add(body, ui.label(question.explanation, 14, ui.muted), 6)
            if (retryTile != null) ui.add(body, ui.button("같은 광맥 다시 도전", true) {
                closeDialog()
                walkTo(retryTile)
            }, 10)
            ui.add(body, ui.button("광산으로 돌아가기", retryTile == null) {
                closeDialog()
                completeIfReady()
            }, 6)
            ui.add(body, wordCard(question.word), 10)
        }

    private fun showLevelUp(level: Int, index: Int, celebrate: Boolean = false) {
        val words = game.unlockedLesson(level)
        present("레벨 $level 달성!", ::showBonus, celebrate = celebrate) { body ->
            if (index == 0) ui.add(body, ui.label(game.message, 14, ui.muted))
            ui.add(body, ui.label("새 단어 ${index + 1} / ${words.size}", 15, ui.gold, true), 6)
            ui.add(body, wordCard(words[index]), 7)
            val last = index == words.lastIndex
            ui.add(body, ui.button(if (last) "새 단어 학습 완료" else "다음 단어", true) {
                if (last) showBonus() else showLevelUp(level, index + 1)
            }, 10)
            val navigation = ui.row()
            if (index > 0) ui.addWeighted(navigation, ui.button("이전 단어") { showLevelUp(level, index - 1) })
            ui.addWeighted(navigation, ui.button("건너뛰기") { showBonus() }, if (index > 0) 6 else 0)
            ui.add(body, navigation, 6)
        }
    }

    private fun showBonus() = present("광석 획득", ::declineBonus) { body ->
        ui.add(body, ui.label(game.message))
        ui.add(body, ui.label(experienceLabel(), 14, ui.muted), 6)
        ui.add(body, ui.label("추가 문제를 풀면 같은 광석을 하나 더 얻어요.", 14, ui.muted), 6)
        ui.add(body, ui.button("추가 채광", true) {
            if (game.beginBonus()) showQuestion()
        }, 12)
        ui.add(body, ui.button("광산으로 돌아가기") { closeDialog(); declineBonus() }, 6)
    }

    private fun declineBonus() {
        game.skipBonus()
        refresh()
        completeIfReady()
    }

    private fun completeIfReady() {
        if (game.complete) showCompletion()
    }

    private fun showCompletion() = present("${game.course.label} 탐험 완료") { body ->
        ui.add(body, ui.label("${game.course.label} ${game.levelCount}레벨과 광산 ${game.mines.size}곳을 모두 완료했어요.", 18, ui.green, true))
        ui.add(body, ui.button("계속 탐험하기", true) { closeDialog() }, 12)
    }

    private fun cancelRound() {
        game.cancelRound()
        persist()
        refresh()
        completeIfReady()
    }

    private fun present(title: String, onCancel: () -> Unit = {}, celebrate: Boolean = false, body: (LinearLayout) -> Unit) {
        stopWalking()
        closeDialog()
        dialog = ui.dialog(title, {
            closeDialog()
            onCancel()
        }, celebrate, body)
    }

    private fun closeDialog() {
        quiz?.close()
        quiz = null
        if (::audio.isInitialized) audio.stopSpeech()
        val active = dialog
        dialog = null
        active?.dismiss()
    }

    override fun onPause() {
        stopWalking()
        quiz?.pause()
        if (::audio.isInitialized) audio.pause()
        if (::game.isInitialized) persist()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        quiz?.resume()
    }

    override fun onDestroy() {
        stopWalking()
        closeDialog()
        if (::audio.isInitialized) audio.close()
        super.onDestroy()
    }

    private companion object {
        const val TAG = "WordMinerNative"
    }
}
