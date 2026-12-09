package com.wordminer.prototype

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.random.Random

class Game(val content: Content, val course: Course, saved: String? = null) {
    private data class Terrain(val name: String, val hardness: Int, val durability: Int)

    private class MineProgress(var remaining: Int) {
        val cleared = mutableSetOf<Int>()
        val bonus = mutableSetOf<Int>()
        val damage = mutableMapOf<Int, Int>()
        val seen = mutableSetOf<Int>()
    }

    private class Practice(var dueLevel: Int) {
        var attempts = 0
        var correct = 0
        var reviewStage = 0
        var lastPracticed = 0
        var misses = 0
        var learningHits = 0
    }

    private class Progress(capacities: List<Int>, oreTypes: Set<Char>) {
        var villageIndex = 0
        var mineIndex: Int? = null
        var position = VILLAGE_START
        var coins = 0
        var toolGrade = 1
        var bootGrade = 1
        var bagGrade = 1
        var completedLevels = 0
        var turn = 0
        val mines = capacities.map(::MineProgress)
        val bag = oreTypes.associateWith { 0 }.toMutableMap()
        val practice = mutableMapOf<String, Practice>()
    }

    private data class Phase(val level: Int, val cleared: Int, val required: Int)
    private data class Vein(val offset: Int, val ore: Char, val level: Int, val ordinal: Int)

    private val words = content.words(course)
    private val wordsById = words.associateBy { it.id }
    private val lessons = words.groupBy { it.level }
    private val baseVillages = content.villagesFor(course)
    private val savedJson = if (saved.isNullOrBlank()) null else try {
        JSONObject(saved)
    } catch (_: JSONException) {
        null
    }
    private val legacyMineCount = if (saved.isNullOrBlank()) 0
        else savedJson?.let { savedLegacyMineCount(it, baseVillages.sumOf { village -> village.mines.size }) }
    val villages = buildList {
        var mineIndex = 0
        for (village in baseVillages) add(village.copy(mines = village.mines.map { mine ->
            if (mineIndex++ < (legacyMineCount ?: 0)) mine else mine.withPacing()
        }))
    }
    val mines = villages.flatMap(Village::mines)
    private val villageStarts = villages.runningFold(0) { index, village -> index + village.mines.size }
    private val mineMaps = mines.map { it.rows.joinToString("") }
    private val mineWidths = mines.map { it.rows.first().length }
    private val entrances = mineMaps.mapIndexed { index, map ->
        val offset = map.indexOf('S')
        Cell(offset % mineWidths[index], offset / mineWidths[index])
    }
    private val levelOffsets = mines.runningFold(0) { total, mine -> total + mine.veinTargets.size }
    private val oreCapacity = mines.map { it.veinTargets.sum() }
    val levelCount: Int get() = levelOffsets.last()

    var message: String = "1번 광산 입구를 눌러 첫 광맥을 캐 보세요."
        private set

    private val progress = if (saved.isNullOrBlank()) newProgress() else load(savedJson)
    // Challenges live on screen. The save records completed rewards, so restoring never reopens an offer.
    private var activeVein: Vein? = null
    private var offeredBonus: Vein? = null

    val position: Cell get() = progress.position
    val villageIndex: Int get() = progress.villageIndex
    val village: Village get() = villages[villageIndex]
    val villageMineIndices: IntRange get() = villageMines(villageIndex)
    val previousVillageGate: Cell? get() = WEST_GATE.takeIf { villageIndex > 0 }
    val nextVillageGate: Cell? get() = EAST_GATE.takeIf { villageIndex < villages.lastIndex }
    val canTravelEast: Boolean get() = nextVillageGate != null && remainingInMine(villageMineIndices.last, progress) == 0
    val currentMine: Mine? get() = mineIndex?.let(mines::get)
    val mineIndex: Int? get() = progress.mineIndex
    val width: Int get() = mineIndex?.let { mineWidths[it] } ?: VILLAGE_ROWS.first().length
    val height: Int get() = currentMine?.rows?.size ?: VILLAGE_ROWS.size
    val coins: Int get() = progress.coins
    val toolGrade: Int get() = progress.toolGrade
    val bootGrade: Int get() = progress.bootGrade
    val bagGrade: Int get() = progress.bagGrade
    val bagGear: BagGear get() = bagCatalog[bagGrade - 1]
    val bagCount: Int get() = progress.bag.values.sum()
    val bagFull: Boolean get() = bagCount >= bagGear.capacity
    val bagFullHint: String get() = "가방이 가득 찼어요 ($bagCount / ${bagGear.capacity}). 마을 상점에서 광석을 팔거나 더 큰 가방을 사세요."
    val stepMillis: Long
        get() = stepMillisFor(bootGrade)
    fun stepMillisFor(grade: Int) = (10_500L / content.boots[grade - 1].speed.coerceAtLeast(1)).coerceIn(90L, 210L)
    val completedLevels: Int get() = progress.completedLevels
    val studyLevel: Int get() = (completedLevels + 1).coerceAtMost(levelCount)
    val levelProgress: LevelProgress
        get() {
            val nextMine = progress.mines.indexOfFirst { it.remaining > 0 }
            if (nextMine >= 0) {
                val current = checkNotNull(phase(nextMine))
                return LevelProgress(current.cleared, current.required)
            }
            val lastTarget = mines.last().veinTargets.last()
            return LevelProgress(lastTarget, lastTarget)
        }
    val bag: Map<Char, Int> get() = progress.bag.toMap()
    val bonusAvailable: Boolean get() = offeredBonus != null
    val currentVein: Cell? get() = activeVein?.let { Cell(it.offset % width, it.offset / width) }
    val complete: Boolean get() = completedLevels == levelCount
    val locationName: String get() = currentMine?.name ?: village.name
    val remainingOres: Int get() = mineIndex?.let { remainingInMine(it, progress) } ?: 0

    var round: MiningRound? = null
        private set
    var questionIndex: Int = 0
        private set

    fun firstLevelInMine(index: Int): Int = levelOffsets[index] + 1

    fun unlockedLesson(level: Int): List<Word> = if (level in 1..studyLevel) lessons.getValue(level) else emptyList()

    private fun villageMines(index: Int): IntRange = villageStarts[index] until villageStarts[index + 1]

    private fun yardTile(cell: Cell, index: Int): Char {
        if (cell == WEST_GATE && index > 0) return 'L'
        if (cell == EAST_GATE && index < villages.lastIndex) return 'N'
        val tile = VILLAGE_ROWS[cell.y][cell.x]
        return if (tile in '1'..'5' && tile - '1' >= villages[index].mines.size) '.' else tile
    }

    fun tileAt(cell: Cell): Char? {
        if (!isInBounds(cell)) return null
        val index = mineIndex ?: return yardTile(cell, villageIndex)
        val offset = cell.y * width + cell.x
        return mineTile(index, offset, progress)
    }

    fun isSeen(cell: Cell): Boolean {
        if (!isInBounds(cell)) return false
        val index = mineIndex ?: return true
        return cell.y * width + cell.x in progress.mines[index].seen
    }

    fun hpAt(cell: Cell): Int? {
        val tile = tileAt(cell) ?: return null
        val terrain = TERRAIN[tile] ?: return null
        val index = mineIndex ?: return null
        return progress.mines[index].damage[cell.y * width + cell.x] ?: terrain.durability
    }

    fun mineStatus(index: Int): MineStatus = when {
        index !in mines.indices -> MineStatus.LOCKED
        remainingInMine(index, progress) == 0 -> MineStatus.CLEARED
        index == 0 || remainingInMine(index - 1, progress) == 0 -> MineStatus.OPEN
        else -> MineStatus.LOCKED
    }

    fun stats(wordId: String): WordStats = progress.practice[wordId]?.let {
        WordStats(it.attempts, it.correct, it.reviewStage)
    } ?: WordStats(0, 0)

    // The final tile can be interacted with. Intermediate tiles must be explored floor.
    fun routeTo(target: Cell): List<Cell>? {
        if (!isSeen(target) || tileAt(target) == '#') return null
        val start = position
        if (start == target) return listOf(target)
        val previous = mutableMapOf(start to start)
        val frontier = ArrayDeque<Cell>().apply { add(start) }
        while (frontier.isNotEmpty()) {
            val cell = frontier.removeFirst()
            for ((dx, dy) in NEIGHBORS) {
                val step = cell.offset(dx, dy)
                if (step in previous || !isSeen(step)) continue
                if (step == target) {
                    val path = mutableListOf(target)
                    var ancestor = cell
                    while (ancestor != start) {
                        path.add(ancestor)
                        ancestor = previous.getValue(ancestor)
                    }
                    return path.asReversed()
                }
                if (tileAt(step) == '.') {
                    previous[step] = cell
                    frontier.add(step)
                }
            }
        }
        return null
    }

    fun tap(cell: Cell): Action {
        if (round != null || bonusAvailable) return Action.NONE
        val tile = tileAt(cell) ?: return Action.NONE
        if (abs(position.x - cell.x) + abs(position.y - cell.y) > 1 || tile == '#') return Action.NONE

        val index = mineIndex
        if (index == null) {
            if (tile == 'H') {
                progress.position = cell
                message = "광석을 팔거나 장비를 살 수 있어요."
                return Action.SHOP
            }
            if (tile in '1'..'5') return enterMine(villageMineIndices.first + (tile - '1'))
            if (tile == 'L' || tile == 'N') return travel(tile == 'N')
        } else {
            if (tile == 'S') return exitMine(index)
            val offset = cell.y * width + cell.x
            content.ores[tile]?.let { ore ->
                if (bagFull) {
                    message = bagFullHint
                    return Action.BAG_FULL
                }
                if (!hasTool(ore.name + " 광맥", ore.hardness)) return Action.NONE
                val phase = checkNotNull(phase(index))
                val vein = Vein(offset, tile, phase.level, phase.cleared)
                startRound(vein, makePlan(phase, ore.questionCount(index + 1, offset)), bonus = false)
                message = "${ore.name} 광맥을 발견했어요."
                return Action.QUIZ
            }
            TERRAIN[tile]?.let { terrain ->
                if (!hasTool(terrain.name, terrain.hardness)) return Action.NONE
                return hitTerrain(index, offset, terrain)
            }
        }

        if (cell == position) return Action.NONE
        progress.position = cell
        if (index != null) reveal(index)
        return Action.MOVED
    }

    fun answer(isCorrect: Boolean): AnswerResult {
        val current = round ?: return AnswerResult.FAILED
        val word = current.plan[questionIndex]
        recordAnswer(word, current.level, isCorrect)
        if (!isCorrect) {
            endRound()
            message = if (current.bonus) "추가 채광에 실패했어요. 기본 광석은 가방에 있어요."
            else "채광에 실패했어요. 같은 광맥에서 다시 도전할 수 있어요."
            return AnswerResult.FAILED
        }

        if (questionIndex + 1 < current.plan.size) {
            questionIndex++
            return AnswerResult.NEXT
        }

        val index = checkNotNull(mineIndex)
        val vein = checkNotNull(activeVein)
        val mine = progress.mines[index]
        val oreName = content.ores.getValue(vein.ore).name
        endRound()
        if (current.bonus) {
            check(mine.bonus.add(vein.offset))
            awardOre(vein.ore)
            message = if (complete) "${oreName} 광석을 하나 더 얻었어요. 마을을 완주했어요!"
            else "추가 채광 성공! ${oreName} 광석을 하나 더 얻었어요."
            return AnswerResult.FINISHED
        }

        val before = checkNotNull(phase(index))
        check(mine.cleared.add(vein.offset))
        mine.remaining--
        if (before.cleared + 1 == before.required) progress.completedLevels++
        awardOre(vein.ore)
        for (entry in current.plan.filter { it.level == current.level }) {
            val practice = practice(entry)
            practice.learningHits = (practice.learningHits + 1).coerceAtMost(REQUIRED_HITS)
        }
        offeredBonus = vein
        val reward = "${oreName} 광석 1개를 얻었어요."
        message = when {
            complete -> "$reward ${gameCourseCompletion()}"
            remainingOres == 0 && index == villageMineIndices.last -> "$reward 다음 마을로 가는 길이 열렸어요."
            remainingOres == 0 -> "$reward 광산을 클리어했어요. 다음 광산이 열렸어요."
            before.cleared + 1 == before.required -> "$reward 레벨 ${before.level} 학습을 완료했어요."
            else -> "$reward 레벨 ${before.level} 진행 ${before.cleared + 1}/${before.required}."
        }
        return AnswerResult.BONUS_OFFER
    }

    fun cancelRound() {
        val current = round ?: return
        endRound()
        message = if (current.bonus) "추가 채광을 그만뒀어요. 기본 광석은 가방에 있어요."
        else "채광을 그만뒀어요. 같은 광맥에서 다시 도전할 수 있어요."
    }

    fun beginBonus(): Boolean {
        val vein = offeredBonus ?: return false
        offeredBonus = null
        if (bagFull) {
            message = bagFullHint
            return false
        }
        val ore = content.ores.getValue(vein.ore)
        val questionLimit = ore.questionCount(checkNotNull(mineIndex) + 1, vein.offset)
        startRound(vein.copy(ordinal = 2), makeBonusPlan(vein.level, questionLimit), bonus = true)
        message = "추가 채광에 성공하면 ${ore.name} 광석을 하나 더 얻어요."
        return true
    }

    fun skipBonus() {
        offeredBonus = null
    }

    fun sellOre(): Boolean {
        if (!atShop()) return false
        val proceeds = progress.bag.entries.sumOf { (ore, count) -> content.ores.getValue(ore).value * count }
        if (proceeds == 0) return false
        progress.coins += proceeds
        for (entry in progress.bag.entries) entry.setValue(0)
        message = "광석을 팔아 $proceeds 코인을 받았어요."
        return true
    }

    fun canUpgradePickaxe(): Boolean = atShop() && content.pickaxes.getOrNull(toolGrade)?.let {
        coins >= it.price && toolGrade >= it.requiresTool
    } == true

    fun canUpgradeBoot(): Boolean = atShop() && content.boots.getOrNull(bootGrade)?.let {
        coins >= it.price && toolGrade >= it.requiresTool
    } == true

    fun upgradePickaxe(): Boolean {
        if (!canUpgradePickaxe()) return false
        val next = content.pickaxes[toolGrade]
        progress.coins -= next.price
        progress.toolGrade++
        message = "${next.name} 장착 완료!"
        return true
    }

    fun upgradeBoot(): Boolean {
        if (!canUpgradeBoot()) return false
        val next = content.boots[bootGrade]
        progress.coins -= next.price
        progress.bootGrade++
        message = "${next.name} 장착 완료!"
        return true
    }

    fun canUpgradeBag(): Boolean = atShop() && bagCatalog.getOrNull(bagGrade)?.let { coins >= it.price } == true

    fun upgradeBag(): Boolean {
        if (!canUpgradeBag()) return false
        val next = bagCatalog[bagGrade]
        progress.coins -= next.price
        progress.bagGrade++
        message = "${next.name} 장착 완료! 광석을 ${next.capacity}개까지 담을 수 있어요."
        return true
    }

    fun save(): String = JSONObject().apply {
        put("version", SAVE_VERSION)
        put("legacyMineCount", legacyMineCount ?: 0)
        put("course", course.key)
        put("village", villageIndex)
        put("mine", mineIndex ?: -1)
        put("x", position.x)
        put("y", position.y)
        put("coins", coins)
        put("tool", toolGrade)
        put("boot", bootGrade)
        put("bagGrade", bagGrade)
        put("turn", progress.turn)
        put("bag", JSONObject().apply {
            for ((ore, count) in progress.bag) put(ore.toString(), count)
        })
        put("mines", JSONArray().apply {
            val lastVisited = progress.mines.indexOfLast { it.seen.isNotEmpty() }
            for (index in 0..lastVisited) put(JSONObject().apply {
                val mine = progress.mines[index]
                put("cleared", JSONArray(mine.cleared.toList()))
                put("bonus", JSONArray(mine.bonus.toList()))
                put("seen", JSONArray(mine.seen.toList()))
                put("damage", JSONObject().apply {
                    for ((offset, hp) in mine.damage) put(offset.toString(), hp)
                })
            })
        })
        put("words", JSONObject().apply {
            for ((id, practice) in progress.practice) put(id, JSONObject().apply {
                put("attempts", practice.attempts)
                put("correct", practice.correct)
                put("reviewStage", practice.reviewStage)
                put("dueLevel", practice.dueLevel)
                put("lastPracticed", practice.lastPracticed)
                put("misses", practice.misses)
                put("learningHits", practice.learningHits)
            })
        })
    }.toString()

    private fun isInBounds(cell: Cell): Boolean = cell.x in 0 until width && cell.y in 0 until height

    private fun mineTile(index: Int, offset: Int, data: Progress): Char =
        if (offset in data.mines[index].cleared) '.' else mineMaps[index][offset]

    private fun remainingInMine(index: Int, data: Progress): Int =
        data.mines[index].remaining

    private fun completedInMine(index: Int, data: Progress): Int {
        var mined = oreCapacity[index] - remainingInMine(index, data)
        return mines[index].veinTargets.takeWhile { target ->
            mined -= target
            mined >= 0
        }.size
    }

    private fun phase(index: Int): Phase? {
        var cleared = oreCapacity[index] - remainingInMine(index, progress)
        for ((phase, required) in mines[index].veinTargets.withIndex()) {
            if (cleared < required) return Phase(levelOffsets[index] + phase + 1, cleared, required)
            cleared -= required
        }
        return null
    }

    private fun atShop(): Boolean = mineIndex == null && tileAt(position) == 'H'

    private fun enterMine(index: Int): Action {
        if (mineStatus(index) == MineStatus.LOCKED) {
            message = "먼저 ${index}번 광산의 광석을 모두 캐세요."
            return Action.NONE
        }
        progress.mineIndex = index
        progress.position = entrances[index]
        reveal(index)
        message = mineMessage(index, progress)
        return Action.ENTERED
    }

    private fun exitMine(index: Int): Action {
        progress.position = Cell(GATE_COLUMNS[index - villageMineIndices.first], 2)
        progress.mineIndex = null
        message = when {
            complete -> gameCourseCompletion()
            canTravelEast -> "오른쪽 길로 다음 마을에 갈 수 있어요."
            else -> "마을로 나왔어요. 상점은 왼쪽에 있어요."
        }
        return Action.EXITED
    }

    private fun travel(east: Boolean): Action {
        if (east && !canTravelEast) {
            message = "이 마을의 광산을 모두 클리어하면 다음 마을로 갈 수 있어요."
            return Action.NONE
        }
        progress.villageIndex += if (east) 1 else -1
        progress.position = if (east) WEST_GATE.offset(1, 0) else EAST_GATE.offset(-1, 0)
        message = "${village.name}에 도착했어요."
        return Action.TRAVELLED
    }

    private fun gameCourseCompletion() = "${course.label} 과정의 모든 광산을 완료했어요!"

    private fun reveal(index: Int) {
        val seen = progress.mines[index].seen
        seen.add(position.y * width + position.x)
        for ((dx, dy) in NEIGHBORS) {
            val cell = position.offset(dx, dy)
            if (isInBounds(cell)) seen.add(cell.y * width + cell.x)
        }
    }

    private fun hasTool(target: String, hardness: Int): Boolean {
        if (toolGrade >= hardness) return true
        val tool = content.pickaxes.getOrNull(hardness - 1)?.name ?: "등급 $hardness 곡괭이"
        message = "$target 채굴에는 $tool 이상이 필요해요."
        return false
    }

    private fun hitTerrain(index: Int, offset: Int, terrain: Terrain): Action {
        val mine = progress.mines[index]
        val hp = (mine.damage[offset] ?: terrain.durability) - toolGrade
        if (hp <= 0) {
            mine.damage.remove(offset)
            mine.cleared.add(offset)
            message = "${terrain.name}을 깨서 길을 열었어요."
            return Action.BROKEN
        }
        mine.damage[offset] = hp
        message = "${terrain.name} 내구도 $hp."
        return Action.HIT
    }

    private fun startRound(vein: Vein, plan: List<Word>, bonus: Boolean) {
        check(plan.isNotEmpty())
        activeVein = vein
        round = MiningRound(vein.level, plan, bonus, vein.ordinal, content.ores.getValue(vein.ore))
        questionIndex = 0
    }

    private fun endRound() {
        activeVein = null
        round = null
        questionIndex = 0
    }

    private fun awardOre(ore: Char) {
        check(!bagFull)
        progress.bag[ore] = progress.bag.getValue(ore) + 1
    }

    private fun practice(word: Word): Practice = progress.practice.getOrPut(word.id) {
        Practice(word.level + REVIEW_GAPS.first())
    }

    private fun recordAnswer(word: Word, level: Int, isCorrect: Boolean) {
        val practice = practice(word)
        if (progress.turn < COUNTER_LIMIT) progress.turn++
        practice.lastPracticed = progress.turn
        if (practice.attempts < COUNTER_LIMIT) {
            practice.attempts++
            if (isCorrect) practice.correct++
        }
        if (isCorrect) {
            practice.misses = (practice.misses - 1).coerceAtLeast(0)
            if (word.level < level && practice.dueLevel in 1..level) {
                practice.reviewStage++
                practice.dueLevel = REVIEW_GAPS.getOrNull(practice.reviewStage)?.let { level + it } ?: 0
            }
        } else {
            practice.misses = (practice.misses + 1).coerceAtMost(3)
        }
    }

    private fun makePlan(phase: Phase, questionLimit: Int): List<Word> {
        val current = lessons.getValue(phase.level)
        if (phase.level == 1) return current.take(questionLimit)
        val prior = reviewCandidates(phase.level)
        val batchSize = minOf(questionLimit, current.size + prior.size)
        val remaining = phase.required - phase.cleared
        val selected = current.filter { word ->
            val deficit = REQUIRED_HITS - (progress.practice[word.id]?.learningHits ?: 0)
            // Reserve every remaining vein for a word that would otherwise miss its target.
            (deficit > 0 && remaining <= deficit) || Random.nextDouble() < CURRENT_WORD_CHANCES[deficit]
        }.take(batchSize).toMutableList()
        selected += current.filterNot { it in selected }.take((batchSize - selected.size - prior.size).coerceAtLeast(0))
        return interleave(selected, selectReviews(prior, batchSize - selected.size))
    }

    private fun makeBonusPlan(level: Int, questionLimit: Int): List<Word> {
        val current = lessons.getValue(level)
        if (level == 1) return current.take(questionLimit)
        val prior = reviewCandidates(level)
        val reviews = selectReviews(prior, questionLimit)
        return interleave(current.take(questionLimit - reviews.size), reviews)
    }

    private data class Review(val word: Word, val elapsed: Int, val due: Int, val priority: Int)

    private fun reviewCandidates(level: Int): List<Review> = words.filter { it.level < level }.map { word ->
        val practice = progress.practice[word.id]
        val elapsed = progress.turn - (practice?.lastPracticed ?: 0)
        val checkpoint = practice?.dueLevel ?: (word.level + REVIEW_GAPS.first())
        val due = if (checkpoint in 1..level) checkpoint else Int.MAX_VALUE
        val strong = practice != null && practice.attempts >= 4 && practice.correct.toDouble() / practice.attempts >= 0.85
        val penalty = if (due == Int.MAX_VALUE && strong) 8 else 0
        Review(word, elapsed, due, elapsed + (practice?.misses ?: 0) * 4 - penalty)
    }.sortedWith(compareBy<Review> { it.due }.thenByDescending { it.priority }.thenByDescending { it.elapsed })

    private fun selectReviews(prior: List<Review>, budget: Int): List<Word> {
        val selected = prior.take(budget).toMutableList()
        if (budget > 1 && budget < prior.size) {
            val oldest = prior.maxBy { it.elapsed }
            if (oldest !in selected) selected[budget - 1] = oldest
        }
        return selected.map { it.word }
    }

    private fun interleave(current: List<Word>, reviews: List<Word>): List<Word> {
        val size = current.size + reviews.size
        val slots = current.mapIndexed { index, word ->
            val position = if (current.size == 1) size / 2
            else (index * (size - 1.0) / (current.size - 1)).roundToInt()
            position to word
        }.toMap()
        val review = reviews.iterator()
        return List(size) { slots[it] ?: review.next() }
    }

    private fun savedLegacyMineCount(json: JSONObject, mineCount: Int): Int? = try {
        val version = json.integer("version", FIRST_VILLAGE_SAVE_VERSION..SAVE_VERSION)
        if (version >= PACING_SAVE_VERSION) {
            json.integer("legacyMineCount", 0..mineCount)
        } else {
            val snapshots = json.getJSONArray("mines")
            require(snapshots.length() <= mineCount)
            // First-village saves could include empty placeholders for unvisited mines.
            val lastVisited = (0 until snapshots.length()).lastOrNull { index ->
                (snapshots.getJSONObject(index).optJSONArray("seen")?.length() ?: 0) > 0
            } ?: -1
            val current = json.integer("mine", -1 until mineCount)
            maxOf(lastVisited, current) + 1
        }
    } catch (_: JSONException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }

    private fun load(saved: JSONObject?): Progress {
        if (saved == null || legacyMineCount == null) return invalidSave()
        return try {
            readProgress(saved).also { restored ->
                message = when {
                    restored.mineIndex != null -> mineMessage(checkNotNull(restored.mineIndex), restored)
                    restored.completedLevels == levelCount -> gameCourseCompletion()
                    else -> "마을에서 탐험을 이어가세요."
                }
            }
        } catch (_: JSONException) {
            invalidSave()
        } catch (_: IllegalArgumentException) {
            invalidSave()
        }
    }

    private fun newProgress(): Progress = Progress(oreCapacity, content.ores.keys)

    private fun invalidSave(): Progress {
        message = "저장 데이터를 불러올 수 없어 새 게임을 시작했어요."
        return newProgress()
    }

    private fun mineMessage(index: Int, data: Progress): String {
        val remaining = remainingInMine(index, data)
        return if (remaining == 0) "이 광산의 광석을 모두 캤어요."
        else "${mines[index].name}에 남은 광맥 ${remaining}곳."
    }

    private fun readProgress(json: JSONObject): Progress {
        val version = json.integer("version", FIRST_VILLAGE_SAVE_VERSION..SAVE_VERSION)
        require(json.getString("course") == course.key)
        val result = newProgress()
        result.villageIndex = if (version == FIRST_VILLAGE_SAVE_VERSION) 0 else json.integer("village", villages.indices)
        result.mineIndex = json.integer("mine", -1..mines.lastIndex).takeUnless { it == -1 }
        val villageMines = villageMines(result.villageIndex)
        result.mineIndex?.let { require(it in villageMines) }
        result.toolGrade = json.integer("tool", 1..content.pickaxes.size)
        result.bootGrade = json.integer("boot", 1..content.boots.size)
        if (version >= BAG_SAVE_VERSION) result.bagGrade = json.integer("bagGrade", 1..bagCatalog.size)
        require(content.boots[result.bootGrade - 1].requiresTool <= result.toolGrade)
        result.turn = json.integer("turn", 0..COUNTER_LIMIT)
        val savedMines = json.getJSONArray("mines")
        if (version == FIRST_VILLAGE_SAVE_VERSION) require(savedMines.length() == villages.first().mines.size)
        else require(savedMines.length() <= result.mines.size)
        for (index in 0 until savedMines.length()) readMine(savedMines.getJSONObject(index), index, result)
        require(villageMines.first == 0 || remainingInMine(villageMines.first - 1, result) == 0)
        val lastCompleted = result.mines.indices.sumOf { completedInMine(it, result) }
        result.completedLevels = lastCompleted
        readLocation(json, result)
        readEconomy(json, result)
        readPractice(json.getJSONObject("words"), lastCompleted, result)
        return result
    }

    private fun readMine(json: JSONObject, index: Int, result: Progress) {
        val mine = result.mines[index]
        val map = mineMaps[index]
        val offsets = map.indices
        val cleared = json.getJSONArray("cleared")
        require(cleared.length() <= map.length)
        for (i in 0 until cleared.length()) {
            val offset = integer(cleared.get(i), offsets)
            val tile = map[offset]
            require(tile in content.ores || tile in TERRAIN)
            require(mine.cleared.add(offset))
        }
        val bonus = json.getJSONArray("bonus")
        require(bonus.length() <= oreCapacity[index])
        for (i in 0 until bonus.length()) {
            val offset = integer(bonus.get(i), offsets)
            require(offset in mine.cleared && map[offset] in content.ores)
            require(mine.bonus.add(offset))
        }
        val seen = json.getJSONArray("seen")
        require(seen.length() <= map.length)
        for (i in 0 until seen.length()) require(mine.seen.add(integer(seen.get(i), offsets)))
        val damage = json.getJSONObject("damage")
        for (key in damage.keys()) {
            val offset = requireNotNull(key.toIntOrNull()).also { require(it in offsets && key == it.toString()) }
            val terrain = requireNotNull(TERRAIN[map[offset]])
            require(offset !in mine.cleared)
            mine.damage[offset] = damage.integer(key, 1 until terrain.durability)
        }
        require(mine.seen.containsAll(mine.cleared) && mine.seen.containsAll(mine.damage.keys))
        if (index > 0 && remainingInMine(index - 1, result) != 0) require(mine.seen.isEmpty())
        mine.remaining -= mine.cleared.count { map[it] in content.ores }
    }

    private fun readLocation(json: JSONObject, result: Progress) {
        val index = result.mineIndex
        val columnCount = index?.let { mineWidths[it] } ?: VILLAGE_ROWS.first().length
        val rowCount = index?.let { mines[it].rows.size } ?: VILLAGE_ROWS.size
        result.position = Cell(json.integer("x", 0 until columnCount), json.integer("y", 0 until rowCount))
        val (x, y) = result.position
        if (index == null) {
            require(yardTile(result.position, result.villageIndex) in ".H12345")
        } else {
            val offset = y * columnCount + x
            require(mineTile(index, offset, result) in ".S" && offset in result.mines[index].seen)
            require(index == 0 || remainingInMine(index - 1, result) == 0)
        }
    }

    private fun readEconomy(json: JSONObject, result: Progress) {
        val awarded = content.ores.keys.associateWith { 0 }.toMutableMap()
        for ((index, mine) in result.mines.withIndex()) {
            for (offset in mine.cleared) {
                val tile = mineMaps[index][offset]
                if (tile in content.ores) awarded[tile] = awarded.getValue(tile) + 1
            }
            for (offset in mine.bonus) {
                val ore = mineMaps[index][offset]
                awarded[ore] = awarded.getValue(ore) + 1
            }
        }
        val bag = json.getJSONObject("bag")
        require(bag.length() == awarded.size)
        var proceeds = 0
        for ((ore, total) in awarded) {
            val owned = bag.integer(ore.toString(), 0..total)
            result.bag[ore] = owned
            proceeds += (total - owned) * content.ores.getValue(ore).value
        }
        val spent = content.pickaxes.take(result.toolGrade).drop(1).sumOf { it.price } +
            content.boots.take(result.bootGrade).drop(1).sumOf { it.price } +
            bagCatalog.take(result.bagGrade).drop(1).sumOf { it.price }
        result.coins = json.integer("coins", 0..proceeds)
        // Every awarded ore is either still in the bag or contributes to sale proceeds.
        require(result.coins == proceeds - spent)
    }

    private fun readPractice(json: JSONObject, lastCompleted: Int, result: Progress) {
        for (id in json.keys()) {
            val word = requireNotNull(wordsById[id])
            require(word.level <= lastCompleted + 1)
            val entry = json.getJSONObject(id)
            val stage = entry.integer("reviewStage", 0..REVIEW_GAPS.size)
            val due = when (stage) {
                0 -> (word.level + REVIEW_GAPS.first()).let { it..it }
                REVIEW_GAPS.size -> 0..0
                else -> (word.level + REVIEW_GAPS.take(stage + 1).sum())..(levelCount + REVIEW_GAPS[stage])
            }
            val stats = Practice(entry.integer("dueLevel", due))
            stats.attempts = entry.integer("attempts", 1..result.turn)
            stats.correct = entry.integer("correct", 0..stats.attempts)
            require(stage <= stats.correct && word.level + REVIEW_GAPS.take(stage).sum() <= lastCompleted + 1)
            stats.reviewStage = stage
            stats.lastPracticed = entry.integer("lastPracticed", stats.attempts..result.turn)
            stats.misses = entry.integer("misses", 0..3)
            stats.learningHits = entry.integer("learningHits", 0..minOf(REQUIRED_HITS, stats.correct))
            result.practice[id] = stats
        }
        val attempts = result.practice.values.sumOf { it.attempts.toLong() }
        require(attempts.coerceAtMost(COUNTER_LIMIT.toLong()) == result.turn.toLong())
    }

    private fun JSONObject.integer(key: String, range: IntRange): Int = integer(get(key), range)

    private fun integer(value: Any, range: IntRange): Int {
        val number = when (value) {
            is Int -> value.toLong()
            is Long -> value
            else -> throw IllegalArgumentException("Save value must be an integer")
        }
        require(number in range.first.toLong()..range.last.toLong())
        return number.toInt()
    }

    private companion object {
        const val FIRST_VILLAGE_SAVE_VERSION = 1
        const val BAG_SAVE_VERSION = 3
        const val PACING_SAVE_VERSION = 4
        const val SAVE_VERSION = PACING_SAVE_VERSION
        const val COUNTER_LIMIT = 1_000_000_000
        const val REQUIRED_HITS = 3
        val REVIEW_GAPS = listOf(2, 5, 12)
        val CURRENT_WORD_CHANCES = listOf(0.30, 0.60, 0.70, 0.80)
        val TERRAIN = mapOf(
            'd' to Terrain("흙", 1, 2),
            'r' to Terrain("바위", 2, 3),
            'q' to Terrain("단단한 암석", 4, 9),
            'b' to Terrain("심층암", 6, 14),
            'v' to Terrain("보석층 암석", 7, 18),
        )
        val VILLAGE_START = Cell(2, 2)
        val WEST_GATE = Cell(0, 3)
        val EAST_GATE = Cell(20, 3)
        val GATE_COLUMNS = listOf(4, 8, 12, 16, 19)
        val VILLAGE_ROWS = listOf(
            "#####################",
            "#####################",
            "#H..1...2...3...4..5#",
            "#...................#",
            "#####################",
            "#####################",
        )
        val NEIGHBORS = listOf(Cell(0, -1), Cell(0, 1), Cell(1, 0), Cell(-1, 0))
    }
}
