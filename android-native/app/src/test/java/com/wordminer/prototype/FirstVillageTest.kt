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

    @Test
    fun bothCoursesCanClearTheFullCampaignWithBaseVeinsAlone() {
        for (course in Course.entries) {
            var game = Game(content, course)
            val english = course == Course.ENGLISH
            assertEquals(if (english) 3000 else 810, content.words(course).size)
            assertEquals(if (english) 1000 else 270, game.levelCount)
            assertEquals(if (english) 200 else 54, game.mines.size)
            assertEquals(if (english) 40 else 11, game.villages.size)
            assertEquals(MineStatus.LOCKED, game.mineStatus(1))
            assertEquals(3, game.unlockedLesson(1).size)
            assertTrue(game.unlockedLesson(2).isEmpty())
            assertFalse(game.canTravelEast)

            for (index in game.mines.indices) {
                val gate = '1' + (index - game.villageMineIndices.first)
                assertEquals(MineStatus.OPEN, game.mineStatus(index))
                assertEquals(Action.ENTERED, activate(game) { it == gate })
                while (game.remainingOres > 0) {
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
                    assertEquals(Action.QUIZ, follow(game, route))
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
    fun firstVillageSaveMigratesWithPositionAndRewards() {
        val game = Game(content, Course.VIETNAMESE)
        activate(game) { it == '1' }
        activate(game, dig = true) { it in content.ores }
        assertEquals(AnswerResult.BONUS_OFFER, clearRound(game))
        game.skipBonus()
        val old = JSONObject(game.save()).apply {
            put("version", 1)
            remove("village")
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
