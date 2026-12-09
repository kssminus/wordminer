package com.wordminer.prototype

import org.json.JSONObject
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class FirstVillageTest {
    private val content = ContentLoader.decode(
        JSONObject(File(System.getProperty("wordMinerContent")!!).readText()),
    )
    private val originalContent by lazy {
        content.copy(villages = content.villages.map { village ->
            village.copy(mines = village.mines.map { it.copy(pacedRows = it.rows, pacedVeinTargets = it.veinTargets) })
        })
    }

    @Test
    fun allAvailableCoursesCanClearTheFullCampaignWithBaseVeinsAlone() {
        for (course in content.availableCourses) {
            var game = Game(content, course)
            val (levels, mines, villages) = when (course) {
                Course.ENGLISH -> Triple(1000, 200, 40)
                Course.VIETNAMESE -> Triple(270, 54, 11)
                Course.JAPANESE, Course.CHINESE -> {
                    val count = content.words(course).size
                    assertTrue(count == 300 || count == 1005)
                    if (count == 1005) Triple(335, 67, 14) else Triple(100, 20, 4)
                }
            }
            assertEquals(levels * 3, content.words(course).size)
            assertEquals(levels, game.levelCount)
            assertEquals(mines, game.mines.size)
            assertEquals(villages, game.villages.size)
            assertEquals(MineStatus.LOCKED, game.mineStatus(1))
            assertEquals(3, game.unlockedLesson(1).size)
            assertTrue(game.unlockedLesson(2).isEmpty())
            assertFalse(game.canTravelEast)

            for (index in game.mines.indices) {
                val gate = '1' + (index - game.villageMineIndices.first)
                assertEquals(MineStatus.OPEN, game.mineStatus(index))
                assertEquals(Action.ENTERED, activate(game) { it == gate })
                while (game.remainingOres > 0) {
                    if (game.bagFull) {
                        assertEquals(Action.EXITED, activate(game) { it == 'S' })
                        assertEquals(Action.SHOP, activate(game) { it == 'H' })
                        assertTrue(game.sellOre())
                        assertEquals(Action.ENTERED, activate(game) { it == gate })
                    }
                    val route = route(game, dig = true) {
                        content.ores[it]?.hardness?.let { grade -> grade <= game.toolGrade } == true
                    }
                    if (route == null) {
                        assertEquals(Action.EXITED, activate(game) { it == 'S' })
                        assertEquals(Action.SHOP, activate(game) { it == 'H' })
                        game.sellOre()
                        assertTrue("Need an affordable pickaxe in mine ${index + 1}", game.upgradePickaxe())
                        if (game.bootGrade == 1) assertTrue(game.upgradeBoot())
                        assertEquals(Action.ENTERED, activate(game) { it == gate })
                        continue
                    }
                    val target = route.last()
                    val ore = content.ores.getValue(checkNotNull(game.tileAt(target)))
                    assertEquals(Action.QUIZ, follow(game, route))
                    val round = checkNotNull(game.round)
                    assertEquals(minOf(round.level * 3, ore.questionCount(index + 1, target.y * game.width + target.x)),
                        round.plan.size)
                    assertEquals(round.plan.size, round.plan.distinctBy { it.id }.size)
                    assertEquals("${ore.name} 광맥 채광 · 1/${round.plan.size}", round.questionTitle(game.questionIndex))
                    assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
                    game.skipBonus()
                }
                assertEquals(Action.EXITED, activate(game) { it == 'S' })
                assertEquals(MineStatus.CLEARED, game.mineStatus(index))
                assertEquals((index + 1) * 5, game.completedLevels)
                assertEquals(3, game.unlockedLesson(game.studyLevel).size)
                assertTrue(game.unlockedLesson(game.studyLevel + 1).isEmpty())

                if (index == game.villageMineIndices.last && !game.complete) {
                    assertTrue(game.canTravelEast)
                    assertEquals(Action.TRAVELLED, activate(game) { it == 'N' })
                    val village = game.villageIndex
                    val completed = game.completedLevels
                    game = Game(content, course, game.save())
                    assertEquals(village, game.villageIndex)
                    assertEquals(completed, game.completedLevels)
                    assertEquals(Action.TRAVELLED, activate(game) { it == 'L' })
                    assertEquals(village - 1, game.villageIndex)
                    assertEquals(Action.TRAVELLED, activate(game) { it == 'N' })
                    assertEquals(village, game.villageIndex)
                }
            }
            game = Game(content, course, game.save())
            assertTrue(game.complete)
            assertEquals(game.levelCount, game.studyLevel)
            assertNull(game.nextVillageGate)
            assertTrue(content.words(course).all { game.stats(it.id).correct >= 3 })
        }
    }

    @Test
    fun fullBagBlocksMiningWithoutSpendingTheVeinAndUpgradePersists() {
        var game = Game(originalContent, Course.VIETNAMESE)
        assertEquals(12, game.bagGear.capacity)
        assertFalse(game.upgradeBag())
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        while (game.bagCount < game.bagGear.capacity) {
            assertEquals(Action.QUIZ, activate(game, dig = true) { it == 'C' })
            assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
            if (game.bagFull) {
                assertFalse(game.beginBonus())
            } else if (game.bagCount == game.bagGear.capacity - 1) {
                assertTrue(game.beginBonus())
                assertEquals(AnswerResult.FINISHED, clearRound(game))
            } else game.skipBonus()
        }
        val remaining = game.remainingOres
        val earned = game.completedLevels
        assertTrue(game.bagFull)
        assertEquals(Action.BAG_FULL, activate(game, dig = true) { it == 'C' })
        assertEquals(remaining, game.remainingOres)
        assertEquals(earned, game.completedLevels)
        assertNull(game.round)

        val legacy = JSONObject(game.save()).apply { put("version", 2); remove("bagGrade"); remove("legacyMineCount") }
        game = Game(content, Course.VIETNAMESE, legacy.toString())
        assertEquals(12, game.bagCount)
        assertEquals(1, game.bagGrade)
        assertEquals(Action.EXITED, activate(game) { it == 'S' })
        assertEquals(Action.SHOP, activate(game) { it == 'H' })
        assertFalse(game.upgradeBag())
        assertTrue(game.sellOre())
        assertEquals(48, game.coins)
        assertTrue(game.upgradeBag())
        assertEquals(8, game.coins)
        game = Game(content, Course.VIETNAMESE, game.save())
        assertEquals(2, game.bagGrade)
        assertEquals(24, game.bagGear.capacity)
        assertEquals(0, game.bagCount)
        assertEquals(8, game.coins)
        assertFalse(game.canUpgradeBag())
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        assertEquals(Action.QUIZ, activate(game, dig = true) { it == 'C' })
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        assertEquals(remaining - 1, game.remainingOres)
    }

    @Test
    fun japaneseReadingAndChineseToneUseTheEditorialAnswer() {
        if (Course.JAPANESE !in content.availableCourses || Course.CHINESE !in content.availableCourses) return
        val japanese = content.words(Course.JAPANESE).first { it.text == "私" }
        val reading = QuizFactory.create(content, Course.JAPANESE, japanese, japanese.level, 1, 0, 42)
        assertEquals(QuestionMode.KANA_READING, reading.mode)
        assertEquals("わたし", reading.correct)
        assertEquals(4, reading.options.toSet().size)

        val supplementaryHan = japanese.copy(text = "𠮷", reading = "よし")
        val supplementaryReading = QuizFactory.create(content, Course.JAPANESE, supplementaryHan, japanese.level, 1, 0, 42)
        assertEquals(QuestionMode.KANA_READING, supplementaryReading.mode)
        assertEquals("よし", supplementaryReading.correct)

        val kanaOnly = japanese.copy(text = "わたし", reading = "わたし")
        assertEquals(QuestionMode.MEANING, QuizFactory.create(content, Course.JAPANESE, kanaOnly, japanese.level, 1, 0, 42).mode)
        val chinese = content.words(Course.CHINESE).first { it.text == "谢谢" }
        val questions = (0..50).map { seed -> QuizFactory.create(content, Course.CHINESE, chinese, 1, 1, 0, seed) }
        assertTrue(questions.all { it.mode == QuestionMode.PINYIN_TONE && it.options.size == 5 && it.correct in it.options })
        assertEquals(setOf("4성", "경성"), questions.map { it.correct }.toSet())
        assertTrue(questions.all { "기본 성조" in it.prompt && "xie" in it.prompt })

        val saved = Game(content, Course.JAPANESE).save()
        assertEquals(Course.JAPANESE, Game(content, Course.JAPANESE, saved).course)
        assertEquals(0, Game(content, Course.CHINESE, saved).completedLevels)
    }

    @Test
    fun firstVillageSaveMigratesWithPositionAndRewards() {
        val game = Game(originalContent, Course.VIETNAMESE)
        activate(game) { it == '1' }
        activate(game, dig = true) { it in content.ores }
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        game.skipBonus()
        val old = JSONObject(game.save()).apply {
            put("version", 1)
            remove("village")
            remove("legacyMineCount")
            val original = getJSONArray("mines")
            while (original.length() < 5) original.put(JSONObject().apply {
                put("cleared", JSONArray())
                put("bonus", JSONArray())
                put("seen", JSONArray())
                put("damage", JSONObject())
            })
        }
        val restored = Game(content, Course.VIETNAMESE, old.toString())
        assertEquals(game.position, restored.position)
        assertEquals(game.mineIndex, restored.mineIndex)
        assertEquals(game.remainingOres, restored.remainingOres)
        assertEquals(game.bag, restored.bag)
        assertEquals(game.stats("xin-chao"), restored.stats("xin-chao"))
        assertEquals(270, restored.levelCount)
        assertEquals(1, JSONObject(restored.save()).getInt("legacyMineCount"))
    }

    @Test
    fun newGamesUseCappedPacingButExistingMinesKeepProgressAndSwitchAtTheNextMine() {
        val course = Course.VIETNAMESE
        val newGame = Game(content, course)
        val curve = newGame.mines.flatMap(Mine::veinTargets)
        assertEquals(listOf(4, 4, 4, 4, 5), curve.take(5))
        assertEquals(14, curve.last())
        assertTrue(curve.zipWithNext().all { (before, after) -> after in before..14 })
        assertEquals(0, JSONObject(newGame.save()).getInt("legacyMineCount"))

        fun clearFirstMineVein(game: Game) {
            if (game.bagFull) {
                assertEquals(Action.EXITED, activate(game) { it == 'S' })
                assertEquals(Action.SHOP, activate(game) { it == 'H' })
                assertTrue(game.sellOre())
                assertEquals(Action.ENTERED, activate(game) { it == '1' })
            }
            assertEquals(Action.QUIZ, activate(game, dig = true) { it in content.ores })
            assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
            game.skipBonus()
        }

        val original = Game(originalContent, course)
        assertEquals(Action.ENTERED, activate(original) { it == '1' })
        repeat(17) { clearFirstMineVein(original) }
        assertEquals(5, original.studyLevel)
        assertEquals(LevelProgress(1, 4), original.levelProgress)
        assertEquals(LevelProgress(0, 4), newGame.levelProgress)
        val oldSave = JSONObject(original.save()).apply { put("version", 3); remove("legacyMineCount") }
        val migrated = Game(content, course, oldSave.toString())
        assertEquals(1, JSONObject(migrated.save()).getInt("legacyMineCount"))
        assertEquals(original.position, migrated.position)
        assertEquals(original.bag, migrated.bag)
        assertEquals(original.coins, migrated.coins)
        assertEquals(original.studyLevel, migrated.studyLevel)
        assertEquals(original.levelProgress, migrated.levelProgress)
        assertEquals(original.remainingOres, migrated.remainingOres)
        assertEquals(original.mines[0].rows, migrated.mines[0].rows)
        assertEquals(original.mines[0].veinTargets, migrated.mines[0].veinTargets)
        assertEquals(newGame.mines[1].veinTargets, migrated.mines[1].veinTargets)

        while (migrated.remainingOres > 0) clearFirstMineVein(migrated)
        assertEquals(6, migrated.studyLevel)
        assertEquals(LevelProgress(0, 5), migrated.levelProgress)
        assertEquals(Action.EXITED, activate(migrated) { it == 'S' })
        assertEquals(Action.ENTERED, activate(migrated) { it == '2' })
        val restored = Game(content, course, migrated.save())
        assertEquals(1, restored.mineIndex)
        assertEquals(migrated.position, restored.position)
        assertEquals(newGame.mines[1].veinTargets.sum(), restored.remainingOres)
        assertEquals(1, JSONObject(restored.save()).getInt("legacyMineCount"))
    }

    @Test
    fun failedOrAbandonedAttemptsDoNotDuplicateOre() {
        val game = Game(content, Course.VIETNAMESE)
        activate(game) { it == '1' }
        assertEquals(Action.QUIZ, activate(game, dig = true) { it in content.ores })
        val vein = game.currentVein!!
        val ore = game.tileAt(vein)!!
        val initialOres = game.remainingOres
        val wordId = game.round!!.plan.first().id
        assertEquals(AnswerResult.FAILED, game.answer(false))
        assertEquals(1, game.stats(wordId).attempts)
        assertEquals(0, game.bag.values.sum())
        assertEquals(ore, game.tileAt(vein))
        assertEquals(initialOres, game.remainingOres)

        assertEquals(Action.QUIZ, activate(game, dig = true) { it in content.ores })
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        assertEquals('.', game.tileAt(vein))
        assertEquals(1, game.bag.getValue(ore))
        assertEquals(initialOres - 1, game.remainingOres)
        assertTrue(game.beginBonus())
        val restored = Game(content, Course.VIETNAMESE, game.save())
        assertEquals(1, restored.bag.values.sum())
        assertFalse(restored.bonusAvailable)
        assertNull(restored.round)
        assertEquals(game.remainingOres, restored.remainingOres)
        assertEquals(game.position, restored.position)
        assertEquals(0, Game(content, Course.ENGLISH, game.save()).bag.values.sum())
    }

    @Test
    fun touchRouteWalksPastEntrancesAndOnlyActsOnItsDestination() {
        val game = Game(content, Course.VIETNAMESE)
        val lockedGate = Cell(8, 2)
        val route = game.routeTo(lockedGate)!!
        assertEquals(lockedGate, route.last())
        assertTrue(route.dropLast(1).all { game.tileAt(it) == '.' })
        route.dropLast(1).forEach { assertEquals(Action.MOVED, game.tap(it)) }
        assertEquals(Action.NONE, game.tap(lockedGate))
        assertNull(game.mineIndex)

        val firstGate = Cell(4, 2)
        val entry = game.routeTo(firstGate)!!
        entry.dropLast(1).forEach { assertEquals(Action.MOVED, game.tap(it)) }
        assertEquals(Action.ENTERED, game.tap(firstGate))
    }

    @Test
    fun experienceIsAwardedOnSuccessfulBaseMiningAndLevelsUpImmediately() {
        val game = Game(content, Course.VIETNAMESE)
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        val initial = game.levelProgress
        assertEquals(0, initial.earned)
        repeat(initial.required) { earned ->
            assertEquals(Action.QUIZ, activate(game, dig = true) { it in content.ores })
            assertEquals(LevelProgress(earned, initial.required), game.levelProgress)
            assertEquals(1, game.studyLevel)
            assertEquals(AnswerResult.NEXT, game.answer(true))
            assertEquals(earned, game.levelProgress.earned)
            assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
            val afterReward = game.levelProgress
            if (earned + 1 == initial.required) {
                assertEquals(2, game.studyLevel)
                assertEquals(0, afterReward.earned)
            } else {
                assertEquals(1, game.studyLevel)
                assertEquals(earned + 1, afterReward.earned)
            }
            assertTrue(game.beginBonus())
            assertEquals(AnswerResult.FINISHED, clearRound(game))
            assertEquals(afterReward, game.levelProgress)
        }
    }

    @Test
    fun titlesUseTheSameSelectedOreThroughNormalAndBonusQuestions() {
        val game = Game(content, Course.VIETNAMESE)
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        assertEquals(Action.QUIZ, activate(game, dig = true) { it == 'C' })
        assertEquals("구리 광맥 채광 · 1/3", checkNotNull(game.round).questionTitle(game.questionIndex))
        assertEquals(AnswerResult.NEXT, game.answer(true))
        assertEquals("구리 광맥 채광 · 2/3", checkNotNull(game.round).questionTitle(game.questionIndex))
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        assertTrue(game.beginBonus())
        assertEquals("구리 광맥 추가 채광 · 1/3", checkNotNull(game.round).questionTitle(game.questionIndex))
    }

    @Test
    fun oreQuizRangesAndSaleValuesRetainTheirCatalogRules() {
        val symbols = "CIAGXUED"
        val ores = symbols.map(content.ores::getValue)
        assertEquals(listOf(3..3, 4..4, 4..5, 5..5, 5..6, 6..6, 6..7, 7..7),
            ores.map { it.quizMin..it.quizMax })
        assertEquals(listOf(4, 6, 10, 14, 20, 28, 36, 48), ores.map { it.value })
        for (ore in ores) {
            assertEquals((ore.quizMin..ore.quizMax).toSet(), (80..140).map { ore.questionCount(50, it) }.toSet())
        }
    }

    @Test
    fun variableQuizLengthSurvivesReloadAndBonusWithoutExtraXp() {
        val first = content.villages.first()
        val firstMine = first.mines.first()
        val silverMine = firstMine.copy(pacedRows = firstMine.pacedRows.map { it.replace('C', 'A') })
        val accessibleSilver = content.ores + ('A' to content.ores.getValue('A').copy(hardness = 1))
        val testContent = content.copy(
            villages = listOf(first.copy(mines = listOf(silverMine) + first.mines.drop(1))) + content.villages.drop(1),
            ores = accessibleSilver,
        )
        var game = Game(testContent, Course.VIETNAMESE)
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        repeat(4) {
            assertEquals(Action.QUIZ, activate(game, dig = true) { it == 'A' })
            // A fresh course knows only the three first-level words.
            assertEquals(3, checkNotNull(game.round).plan.size)
            assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
            game.skipBonus()
        }

        assertEquals(2, game.studyLevel)
        assertEquals(Action.QUIZ, activate(game, dig = true) { it == 'A' })
        val vein = checkNotNull(game.currentVein)
        val count = checkNotNull(game.round).plan.size
        assertTrue(count in 4..5)
        assertEquals(AnswerResult.FAILED, game.answer(false))
        assertEquals(0, game.levelProgress.earned)
        game = Game(testContent, Course.VIETNAMESE, game.save())
        assertEquals(Action.QUIZ, game.tap(vein))
        assertEquals(count, checkNotNull(game.round).plan.size)
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        assertEquals(1, game.levelProgress.earned)
        assertTrue(game.beginBonus())
        assertEquals(count, checkNotNull(game.round).plan.size)
        assertEquals(AnswerResult.FINISHED, clearRound(game))
        assertEquals(1, game.levelProgress.earned)
        assertEquals(6, game.bag.getValue('A'))
        assertEquals(Action.EXITED, activate(game) { it == 'S' })
        assertEquals(Action.SHOP, activate(game) { it == 'H' })
        assertTrue(game.sellOre())
        assertEquals(60, game.coins)
    }

    @Test
    fun touchRouteUsesRevealedFloorToReachAnOreOrExit() {
        val game = Game(content, Course.VIETNAMESE)
        assertEquals(Action.ENTERED, activate(game) { it == '1' })
        val vein = Cell(5, 7)
        assertNull(game.routeTo(vein))

        val corridor = Cell(3, 7)
        val dirt = Cell(4, 7)
        assertEquals(Action.MOVED, game.tap(corridor))
        assertEquals(Action.HIT, game.tap(dirt))
        assertEquals(Action.BROKEN, game.tap(dirt))
        assertEquals(Action.MOVED, game.tap(dirt))
        assertEquals(Action.MOVED, game.tap(corridor))
        assertEquals(listOf(dirt, vein), game.routeTo(vein))
        assertEquals(Action.MOVED, game.tap(dirt))
        assertEquals(Action.QUIZ, game.tap(vein))
        game.cancelRound()

        val exit = Cell(3, 8)
        assertEquals(listOf(corridor, exit), game.routeTo(exit))
        assertEquals(Action.MOVED, game.tap(corridor))
        assertEquals(Action.EXITED, game.tap(exit))
    }

    private fun clearRound(game: Game): AnswerResult {
        var result = game.answer(true)
        while (result == AnswerResult.NEXT) result = game.answer(true)
        return result
    }

    private fun activate(game: Game, dig: Boolean = false, matches: (Char) -> Boolean): Action {
        val route = checkNotNull(route(game, dig, matches)) { "No path in ${game.locationName}" }
        return follow(game, route)
    }

    private fun follow(game: Game, route: List<Cell>): Action {
        for ((index, cell) in route.withIndex()) {
            var action = game.tap(cell)
            if (index == route.lastIndex) return action
            while (action == Action.HIT) action = game.tap(cell)
            if (action == Action.BROKEN) action = game.tap(cell)
            assertEquals(Action.MOVED, action)
        }
        error("Route ended without an interactive tile")
    }

    private fun route(game: Game, dig: Boolean, matches: (Char) -> Boolean): List<Cell>? {
        val origin = game.position
        if (game.tileAt(origin)?.let(matches) == true) return listOf(origin)
        val frontier = ArrayDeque<Cell>().apply { add(origin) }
        val previous = mutableMapOf(origin to origin)
        val directions = listOf(Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1))
        while (frontier.isNotEmpty()) {
            val cell = frontier.removeFirst()
            for ((dx, dy) in directions) {
                val next = cell.offset(dx, dy)
                val tile = game.tileAt(next) ?: continue
                if (next in previous) continue
                if (matches(tile)) {
                    val path = generateSequence(cell) { previous.getValue(it).takeUnless { parent -> parent == it } }
                        .takeWhile { it != origin }.toList()
                    return path.asReversed() + next
                }
                val walkableRock = dig && (terrainGrades[tile] ?: Int.MAX_VALUE) <= game.toolGrade
                if (tile == '.' || walkableRock) {
                    previous[next] = cell
                    frontier.add(next)
                }
            }
        }
        return null
    }

    private val terrainGrades = mapOf('d' to 1, 'r' to 2, 'q' to 4, 'b' to 6, 'v' to 7)
}
