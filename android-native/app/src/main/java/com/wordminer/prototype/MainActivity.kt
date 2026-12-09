package com.wordminer.prototype

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Dialog
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.EditText
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.IOException

class MainActivity : Activity() {
    private lateinit var content: Content
    private var session: LocalSession? = null
    private val game: Game get() = checkNotNull(session).game
    private lateinit var profiles: LocalProfileRepository
    private lateinit var ui: NativeUi
    private lateinit var audio: GameAudio
    private lateinit var localMenuUi: LocalMenuUi
    private var localMenuRoot: FrameLayout? = null
    private var unregisterGameBack: (() -> Unit)? = null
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
    private val equipmentArt by lazy { EquipmentArt(this) }
    private val leaderboardDelegate = lazy { LeaderboardUi(this, ui) }
    private val leaderboard by leaderboardDelegate
    private lateinit var menuButtons: List<View>
    private lateinit var status: TextView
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
        audio = GameAudio(this).apply { setEffectsEnabled(preferences.getBoolean(EFFECTS_ENABLED, true)) }
        ui.onButtonPressed = audio::button
        localMenuUi = LocalMenuUi(this, ui)
        profiles = LocalProfileRepository(filesDir, content, reportError = { message, error -> Log.w(TAG, message, error) })
        profiles.migrateLegacy()
        showMainMenu()
    }

    private fun setScreen(root: View, padding: Int, vertical: Int) {
        root.setBackgroundColor(ui.background)
        root.setPadding(ui.dp(padding), ui.dp(vertical), ui.dp(padding), ui.dp(vertical))
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.statusBarColor = android.graphics.Color.TRANSPARENT
            window.navigationBarColor = android.graphics.Color.TRANSPARENT
            root.setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(bars.left + ui.dp(padding), bars.top + ui.dp(vertical), bars.right + ui.dp(padding), bars.bottom + ui.dp(vertical))
                insets
            }
        }
        setContentView(root)
        root.requestApplyInsets()
    }

    private fun showMainMenu() {
        val root = localMenuUi.main(profiles.list(), ::showNewGame, ::showOptions, ::resumeProfile)
        localMenuRoot = root
        setScreen(root, padding = 20, vertical = 16)
    }

    private fun showNewGame(): Unit = present("새 게임 · 언어 선택") { body ->
        localMenuUi.courses(body, content.availableCourses, ::showNewProfile)
    }

    private fun showNewProfile(course: Course): Unit = present("새 게임 · ${course.label}", ::showNewGame) { body ->
        localMenuUi.nickname(body, course) { nickname ->
            try {
                enterGame(profiles.create(course, nickname))
                null
            } catch (error: ProfileNameException) {
                error.message
            } catch (error: IOException) {
                Log.w(TAG, "New local profile could not be saved", error)
                SAVE_ERROR
            }
        }
    }

    private fun resumeProfile(id: String) {
        val restored = profiles.resume(id)
        if (restored == null) {
            Toast.makeText(this, "이 게임의 저장 데이터를 읽을 수 없어요.", Toast.LENGTH_LONG).show()
            showMainMenu()
        } else enterGame(restored)
    }

    private fun showOptions(): Unit = present("옵션") { body ->
        val enabled = preferences.getBoolean(EFFECTS_ENABLED, true)
        localMenuUi.options(body, enabled, profiles.list(), { next ->
            preferences.edit().putBoolean(EFFECTS_ENABLED, next).apply()
            audio.setEffectsEnabled(next)
        }, ::confirmReset)
    }

    private fun confirmReset(profile: LocalProfile): Unit = present("진행 초기화 확인", ::showOptions) { body ->
        localMenuUi.reset(body, profile, onConfirm = {
            try {
                profiles.reset(profile.id)
                showMainMenu()
                showOptions()
                Toast.makeText(this, "${profile.name}의 진행을 초기화했어요.", Toast.LENGTH_SHORT).show()
            } catch (error: IOException) {
                Log.w(TAG, "Local profile could not be reset", error)
                Toast.makeText(this, SAVE_ERROR, Toast.LENGTH_LONG).show()
            }
        }, onCancel = ::showOptions)
    }

    private fun enterGame(selected: LocalSession) {
        closeDialog()
        localMenuRoot = null
        session = selected
        if (Build.VERSION.SDK_INT >= 33) {
            val dispatcher = onBackInvokedDispatcher
            val callback = OnBackInvokedCallback(::backFromGame)
            dispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
            unregisterGameBack = { dispatcher.unregisterOnBackInvokedCallback(callback) }
        }
        createWorld()
        refresh()
    }

    private fun backFromGame() {
        when {
            dialog?.isShowing == true -> dialog?.cancel()
            leaderboardDelegate.isInitialized() && leaderboard.isShowing -> leaderboard.dismiss()
            else -> leaveGame()
        }
    }

    @SuppressLint("GestureBackNavigation") // Legacy Back fallback; API 33+ also registers the platform callback above.
    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onBackPressed() {
        if (session != null) backFromGame() else super.onBackPressed()
    }

    private fun leaveGame() {
        if (session == null) return
        stopWalking()
        if (!persist()) {
            Toast.makeText(this, SAVE_ERROR, Toast.LENGTH_LONG).show()
            return
        }
        closeDialog()
        audio.pause()
        if (leaderboardDelegate.isInitialized()) leaderboard.dismiss()
        unregisterGameBack?.invoke()
        unregisterGameBack = null
        board.game = null
        board.onTileTap = null
        session = null
        showMainMenu()
    }

    private fun createWorld() {
        world = ui.column()
        hud = ui.column()
        val header = ui.row()
        val headings = ui.column()
        location = ui.label("", 24, ui.gold, true)
        progress = ui.label("", 13, ui.muted)
        ui.add(headings, location)
        ui.add(headings, progress)
        ui.addWeighted(header, headings)
        val homeButton = ui.button("메인 메뉴", action = ::leaveGame)
        header.addView(homeButton, LinearLayout.LayoutParams(-2, -2).apply { marginStart = ui.dp(6) })
        ui.add(hud, header)

        experience = ui.label("", 13, ui.muted)
        experienceBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        ui.add(hud, experience, 5)
        ui.add(hud, experienceBar, 2)

        equipment = ui.label("", 13, ui.text, true)
        ui.add(hud, equipment, 6)
        menu = ui.column()
        menuButtons = listOf(
            ui.button("광산 지도") { showMap() },
            ui.button("가방") { showBag() },
            ui.button("상태") { showStatus() },
            ui.button("단어장") { showJournal() },
        )
        ui.add(hud, menu, 6)

        board = MineView(this).apply {
            background = ui.shape(ui.panel, radius = 12)
            clipToOutline = true
            game = this@MainActivity.game
            onTileTap = ::walkTo
        }
        feedback = ui.column()
        status = ui.label("", 13, ui.text).apply {
            minLines = 1
            gravity = Gravity.CENTER_VERTICAL
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        ui.add(feedback, status)
        ui.add(feedback, ui.label("바닥을 눌러 이동 · 빛나는 광맥을 눌러 채광", 12, ui.muted), 3)

        railContent = ui.column()
        rail = ScrollView(this).apply { addView(railContent) }
        arrangeWorld(resources.configuration)
        setScreen(world, padding = 12, vertical = 8)
    }

    private fun arrangeWorld(configuration: Configuration) {
        val wide = configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        location.textSize = ui.readableTextSize(if (wide) 18 else 24)
        updateHudLabels(configuration)
        (hud.parent as? ViewGroup)?.removeView(hud)
        (feedback.parent as? ViewGroup)?.removeView(feedback)
        world.removeAllViews()
        world.orientation = if (wide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
        menuButtons.forEach { (it.parent as? ViewGroup)?.removeView(it) }
        menu.removeAllViews()
        menuButtons.chunked(if (wide) 2 else 4).forEachIndexed { index, group ->
            val row = ui.row()
            group.forEachIndexed { column, button -> ui.addWeighted(row, button, if (column == 0) 0 else 6) }
            ui.add(menu, row, if (index == 0) 0 else 6)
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
        if (session != null) {
            arrangeWorld(newConfig)
            world.requestApplyInsets()
        }
        localMenuRoot?.let {
            localMenuUi.fit(it, newConfig)
            it.requestApplyInsets()
        }
        dialog?.let { ui.fitDialog(it, newConfig) }
        quiz?.layoutChoices(newConfig)
        if (leaderboardDelegate.isInitialized()) leaderboard.onConfigurationChanged(newConfig)
    }

    private fun walkTo(target: Cell) {
        if (session == null || dialog?.isShowing == true) return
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
        if (session == null || target == null || dialog?.isShowing == true) {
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
            Action.NONE, Action.BAG_FULL -> Unit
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
            Action.BAG_FULL -> showBagWarning()
            else -> Unit
        }
        return action
    }

    private fun refresh(action: Action = Action.NONE, target: Cell? = null, notice: String? = null) {
        location.text = game.locationName
        val level = if (game.complete) "${game.levelCount}개 레벨 완료" else "레벨 ${game.studyLevel} / ${game.levelCount}"
        progress.text = "${game.course.label} · $level"
        val xp = game.levelProgress
        experience.text = experienceLabel(xp)
        experienceBar.max = xp.required
        experienceBar.progress = xp.earned
        updateHudLabels(resources.configuration)
        status.text = notice ?: game.message
        board.update(action, target)
    }

    private fun updateHudLabels(configuration: Configuration) {
        val compact = configuration.orientation == Configuration.ORIENTATION_LANDSCAPE && configuration.screenHeightDp < 420
        equipment.text = "${game.coins} G   ·   가방 ${game.bagCount}/${game.bagGear.capacity}" +
            (if (game.bagFull && !compact) " (가득 참)" else "") +
            (if (!compact && game.mineIndex != null) "   ·   광맥 ${game.remainingOres}" else "")
        equipment.setTextColor(if (game.bagFull) ui.gold else ui.text)
    }

    private fun experienceLabel(xp: LevelProgress = game.levelProgress) = "경험치 ${xp.earned} / ${xp.required} XP"

    private fun persist(): Boolean {
        walkHandler.removeCallbacks(savePosition)
        val active = session ?: return true
        return try {
            profiles.save(active)
            true
        } catch (error: IOException) {
            Log.w(TAG, "Local campaign could not be saved", error)
            false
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
            val topic = mine.topics[game.course]?.takeIf(String::isNotBlank)?.let { "  ·  $it" }.orEmpty()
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
        ui.add(body, gearPanel(GearType.BAG, game.bagGrade))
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

    private fun showBagWarning() = present("가방이 가득 찼어요") { body ->
        ui.add(body, ui.label(game.bagFullHint, 16, ui.gold, true))
        ui.add(body, ui.label("이 광맥은 그대로예요. 공간을 비우면 다시 채굴할 수 있어요.", 14, ui.muted), 8)
        ui.add(body, ui.button("가방 보기", true) { showBag() }, 12)
        ui.add(body, ui.button("광산으로 돌아가기") { closeDialog() }, 6)
    }

    private fun bagContents(body: LinearLayout) {
        val bag = game.bag
        val held = content.ores.entries.filter { (tile, _) -> bag.getValue(tile) > 0 }.sortedBy { it.value.frame }
        ui.add(body, ui.label("광석  ${game.bagCount} / ${game.bagGear.capacity}개", 17, ui.gold, true), 10)
        val meter = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = game.bagGear.capacity
            progress = game.bagCount.coerceAtMost(max)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        ui.add(body, meter, 3)
        if (game.bagFull) ui.add(body, ui.label(game.bagFullHint, 14, ui.gold), 6)
        if (held.isEmpty()) ui.add(body, ui.label("아직 담긴 광석이 없어요.", 14, ui.muted), 6)

        val totalSlots = ((held.size.coerceAtLeast(1) + 2) / 3) * 3
        for (index in 0 until totalSlots step 3) {
            val row = ui.row()
            for (column in 0..2) {
                val item = held.getOrNull(index + column)
                val cell = ui.column().apply {
                    gravity = Gravity.CENTER_HORIZONTAL
                    background = ui.shape(ui.panel, ui.outline, 8)
                    setPadding(ui.dp(4), ui.dp(7), ui.dp(4), ui.dp(7))
                    minimumHeight = ui.dp(104)
                }
                if (item == null) {
                    val empty = ui.label("—", 22, ui.muted).apply { gravity = Gravity.CENTER }
                    cell.addView(empty, LinearLayout.LayoutParams(-1, ui.dp(44)))
                    ui.add(cell, ui.label("빈 칸", 12, ui.muted).apply { gravity = Gravity.CENTER })
                } else {
                    val count = bag.getValue(item.key)
                    cell.addView(equipmentArt.ore(item.value), LinearLayout.LayoutParams(ui.dp(42), ui.dp(42)))
                    ui.add(cell, ui.label("${item.value.name} × $count", 13, ui.text, true).apply { gravity = Gravity.CENTER })
                    ui.add(cell, ui.label("${item.value.value * count} G", 12, ui.gold).apply { gravity = Gravity.CENTER })
                }
                ui.addWeighted(row, cell, if (column == 0) 0 else 6)
            }
            ui.add(body, row, 6)
        }
    }

    private fun showStatus() = present("장비 상태") { body ->
        ui.add(body, ui.label("${checkNotNull(session).profile.name} · ${game.course.label}", 15, ui.gold, true))
        ui.add(body, ui.label("레벨 ${game.studyLevel}  ·  ${experienceLabel()}  ·  ${game.coins} G", 15, ui.muted), 4)
        ui.add(body, ui.button("프로필·공개 순위") {
            closeDialog()
            leaderboard.show(game.course.key)
        }, 8)
        ui.add(body, gearPanel(GearType.PICKAXE, game.toolGrade), 10)
        ui.add(body, gearPanel(GearType.BOOTS, game.bootGrade), 8)
        ui.add(body, gearPanel(GearType.BAG, game.bagGrade), 8)
        ui.add(body, ui.button("닫기") { closeDialog() }, 12)
    }

    private fun showShop() = present("마을 상점") { body ->
        ui.add(body, ui.label("보유 골드   ${game.coins} G", 18, ui.gold, true))
        val oreCard = ui.card()
        bagContents(oreCard)
        val canSell = game.bagCount > 0
        ui.add(oreCard, ui.button("광석 모두 판매", canSell) { shopTransaction(game::sellOre) }.apply {
            isEnabled = canSell
        }, 8)
        ui.add(body, oreCard, 8)
        gearOffer(body, GearType.PICKAXE, game.toolGrade, game.canUpgradePickaxe(), game::upgradePickaxe)
        gearOffer(body, GearType.BOOTS, game.bootGrade, game.canUpgradeBoot(), game::upgradeBoot)
        gearOffer(body, GearType.BAG, game.bagGrade, game.canUpgradeBag(), game::upgradeBag)
        ui.add(body, ui.button("상점 나가기") { closeDialog() }, 10)
    }

    private fun gearName(type: GearType, grade: Int): String = when (type) {
        GearType.PICKAXE -> content.pickaxes[grade - 1].name
        GearType.BOOTS -> content.boots[grade - 1].name
        GearType.BAG -> bagCatalog[grade - 1].name
    }

    private fun gearPerformance(type: GearType, grade: Int): String = when (type) {
        GearType.PICKAXE -> "채굴 등급 $grade"
        GearType.BOOTS -> "이동 속도 ${content.boots[grade - 1].speed} · 한 칸 ${game.stepMillisFor(grade)} ms"
        GearType.BAG -> "광석 ${bagCatalog[grade - 1].capacity}개 보관"
    }

    private fun gearDescription(type: GearType, grade: Int): String = when (type) {
        GearType.PICKAXE -> "채굴 가능: " + content.ores.values.filter { it.hardness <= grade }
            .sortedBy { it.hardness }.joinToString(", ") { it.name }
        GearType.BOOTS -> "광산과 마을에서 이동을 빠르게 해 줘요."
        GearType.BAG -> bagCatalog[grade - 1].description
    }

    private fun gearPanel(type: GearType, grade: Int, next: Boolean = false): LinearLayout = ui.card().apply {
        val card = this
        val row = ui.row()
        row.addView(equipmentArt.gear(type, grade), LinearLayout.LayoutParams(ui.dp(48), ui.dp(48)))
        val copy = ui.column()
        ui.add(copy, ui.label(if (next) "다음 ${type.label}" else "${type.label} · 장착 중", 12, ui.muted))
        ui.add(copy, ui.label(gearName(type, grade), 17, ui.text, true))
        ui.add(copy, ui.label(gearPerformance(type, grade), 14, ui.gold), 3)
        ui.add(copy, ui.label(gearDescription(type, grade), 13, ui.muted), 2)
        ui.addWeighted(row, copy, 10)
        ui.add(card, row)
    }

    private fun gearOffer(body: LinearLayout, type: GearType, grade: Int, canBuy: Boolean, buy: () -> Boolean) {
        val next = grade + 1
        val nextItem = when (type) {
            GearType.PICKAXE -> content.pickaxes.getOrNull(grade)
            GearType.BOOTS -> content.boots.getOrNull(grade)
            GearType.BAG -> bagCatalog.getOrNull(grade)?.let { Gear(it.name, it.price) }
        }
        val card = gearPanel(type, if (nextItem == null) grade else next, nextItem != null)
        if (nextItem == null) {
            ui.add(card, ui.label("최고 단계", 14, ui.muted), 5)
        } else {
            ui.add(card, ui.label("현재 ${gearName(type, grade)} · ${gearPerformance(type, grade)}", 13, ui.muted), 6)
            if (nextItem.requiresTool > game.toolGrade) {
                ui.add(card, ui.label("곡괭이 ${nextItem.requiresTool}단계 필요", 13, ui.muted), 3)
            }
            ui.add(card, ui.button("구매 후 장착 · ${nextItem.price} G", canBuy) {
                shopTransaction(buy)
            }.apply {
                isEnabled = canBuy
                contentDescription = "${nextItem.name}, 구매 후 장착, ${nextItem.price} 골드"
            }, 8)
        }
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
                textSize = ui.readableTextSize(16)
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
        if (word.reading.isNotBlank() && word.reading != word.text) {
            val label = if (game.course == Course.JAPANESE) "읽기" else "음절별 병음"
            ui.add(card, ui.label("$label  ${word.reading}", 14, ui.gold), 5)
        }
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
                    audio.speak(recorded, course) { played ->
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

    private fun playWord(word: Word) = audio.speak(word.audioPath, game.course) { played ->
        if (!played) Toast.makeText(this, "발음을 재생할 수 없어요.", Toast.LENGTH_SHORT).show()
    }

    private fun showQuestion() {
        val round = game.round ?: return
        val index = game.questionIndex
        val word = round.plan[index]
        val question = QuizFactory.create(content, game.course, word, round.level, round.ordinal, index, kotlin.random.Random.nextInt())
        var screen: QuizScreen? = null
        present(round.questionTitle(index), ::cancelRound) { body ->
            val intro = "${round.plan.size}문제를 모두 맞히면 광석을 얻어요.".takeIf { index == 0 && !round.bonus }
            screen = QuizScreen(this, ui, audio, game.course, question, { dialog?.cancel() }, ::resolveQuestion)
                .also { it.build(body, intro) }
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
            AnswerResult.FINISHED -> {
                if (game.bagFull) Toast.makeText(this, game.bagFullHint, Toast.LENGTH_LONG).show()
                completeIfReady()
            }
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
            if (index == 0) {
                ui.add(body, ui.label(game.message, 14, ui.muted))
                if (game.bagFull) ui.add(body, ui.label(game.bagFullHint, 14, ui.gold), 6)
            }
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
        if (game.bagFull) {
            ui.add(body, ui.label(game.bagFullHint, 14, ui.gold, true), 6)
        } else {
            ui.add(body, ui.label("추가 문제를 풀면 같은 광석을 하나 더 얻어요.", 14, ui.muted), 6)
            ui.add(body, ui.button("추가 채광", true) {
                if (game.beginBonus()) showQuestion()
            }, 12)
        }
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
        if (session != null) persist()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        quiz?.resume()
    }

    override fun onDestroy() {
        stopWalking()
        walkHandler.removeCallbacks(savePosition)
        closeDialog()
        unregisterGameBack?.invoke()
        unregisterGameBack = null
        if (leaderboardDelegate.isInitialized()) leaderboard.close()
        if (::audio.isInitialized) audio.close()
        super.onDestroy()
    }

    private companion object {
        const val TAG = "WordMinerNative"
        const val EFFECTS_ENABLED = "effects_enabled"
        const val SAVE_ERROR = "저장하지 못했어요. 잠시 후 다시 시도해 주세요."
    }
}
