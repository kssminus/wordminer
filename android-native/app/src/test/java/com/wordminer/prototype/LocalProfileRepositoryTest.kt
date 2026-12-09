package com.wordminer.prototype

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

class LocalProfileRepositoryTest {
    @get:Rule val folder = TemporaryFolder()

    private val content = ContentLoader.decode(JSONObject(File(System.getProperty("wordMinerContent")!!).readText()))
    private val disk = object : LocalProfileFiles {
        override fun read(file: File): String = file.readText()
        override fun write(file: File, data: String) {
            val temporary = File(file.parentFile, "${file.name}.new")
            temporary.writeText(data)
            Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        }
    }

    private fun repository(files: LocalProfileFiles = disk) = LocalProfileRepository(folder.root, content, files)
    private fun file(id: String) = File(folder.root, "local-profiles/profile-$id.json")
    private fun legacy(course: Course) = File(folder.root, "campaign-${course.key}.json")

    @Test
    fun openingEmptyMenuDoesNotCreateAProfileAndNamesAreDistinct() {
        val repository = repository()
        repeat(2) {
            repository.migrateLegacy()
            assertTrue(repository.list().isEmpty())
        }
        assertTrue(folder.root.list().orEmpty().isEmpty())
        val first = repository.create(Course.ENGLISH, "")
        val second = repository.create(Course.ENGLISH, "  ")
        val named = repository.create(Course.VIETNAMESE, "  첫 광부  ")
        assertNotEquals(first.profile.id, second.profile.id)
        assertEquals("영어 1", first.profile.name)
        assertEquals("영어 2", second.profile.name)
        assertEquals("첫 광부", named.profile.name)
        assertThrows(ProfileNameException::class.java) { repository.create(Course.ENGLISH, "첫 광부") }
        assertEquals(3, repository.list().size)
        assertTrue(repository.list().all { it.level == 1 })
    }

    @Test
    fun progressIsolatedByIdAndRestoringDoesNotResurrectQuiz() {
        val repository = repository()
        val first = repository.create(Course.ENGLISH, "한 광부")
        val second = repository.create(Course.ENGLISH, "두 광부")
        val secondBefore = file(second.profile.id).readBytes()
        startFirstQuiz(first.game)
        val questionWord = checkNotNull(first.game.round).plan.first()
        assertEquals(AnswerResult.NEXT, first.game.answer(true))
        repository.save(first)

        val reopened = repository().resume(first.profile.id)!!
        assertEquals(first.profile, reopened.profile)
        assertEquals(first.game.position, reopened.game.position)
        assertEquals(0, reopened.game.mineIndex)
        assertEquals(1, reopened.game.stats(questionWord.id).attempts)
        assertNull(reopened.game.round)
        assertFalse(reopened.game.bonusAvailable)
        assertNull(repository.resume(second.profile.id)!!.game.mineIndex)
        assertArrayEquals(secondBefore, file(second.profile.id).readBytes())
        assertThrows(IllegalArgumentException::class.java) {
            repository.save(first.copy(game = Game(content, Course.VIETNAMESE)))
        }
    }

    @Test
    fun validLegacySavesMigrateIndependentlyAndResetCannotReimport() {
        val english = Game(content, Course.ENGLISH)
        startFirstQuiz(english)
        var result = english.answer(true)
        while (result == AnswerResult.NEXT) result = english.answer(true)
        assertEquals(AnswerResult.BONUS_OFFER, result)
        val oldEnglish = JSONObject(english.save()).put("version", 2).apply { remove("bagGrade") }.toString()
        legacy(Course.ENGLISH).writeText(oldEnglish)
        val vietnamese = Game(content, Course.VIETNAMESE)
        assertEquals(Action.MOVED, vietnamese.tap(Cell(3, 2)))
        val oldVietnamese = vietnamese.save()
        legacy(Course.VIETNAMESE).writeText(oldVietnamese)
        val wrongCourse = legacy(Course.JAPANESE).apply { writeText(oldVietnamese) }
        val malformed = legacy(Course.CHINESE).apply { writeText("[broken JSON") }

        val repository = repository()
        repository.migrateLegacy()
        repository.migrateLegacy()
        assertEquals(setOf("legacy-en", "legacy-vi"), repository.list().map { it.profile.id }.toSet())
        val imported = repository.resume("legacy-en")!!
        assertEquals("영어 1", imported.profile.name)
        assertEquals(1, imported.game.bagCount)
        assertFalse(imported.game.bonusAvailable)
        assertEquals(vietnamese.position, repository.resume("legacy-vi")!!.game.position)
        val secondBefore = file("legacy-vi").readBytes()

        repository.reset("legacy-en")
        repository().migrateLegacy()
        val reset = repository.resume("legacy-en")!!
        assertEquals(imported.profile, reset.profile)
        assertEquals(1, reset.game.studyLevel)
        assertEquals(0, reset.game.bagCount)
        assertNull(reset.game.mineIndex)
        assertEquals(2, repository.list().size)
        assertArrayEquals(secondBefore, file("legacy-vi").readBytes())
        assertEquals(oldEnglish, legacy(Course.ENGLISH).readText())
        assertEquals(oldVietnamese, legacy(Course.VIETNAMESE).readText())
        assertEquals(oldVietnamese, wrongCourse.readText())
        assertEquals("[broken JSON", malformed.readText())
    }

    @Test
    fun oldAtomicBackupIsReadWithoutModifyingEitherOriginal() {
        val valid = Game(content, Course.ENGLISH).save()
        val base = legacy(Course.ENGLISH).apply { writeText("partial legacy write") }
        val backup = File(base.parentFile, "${base.name}.bak").apply { writeText(valid) }
        repository().migrateLegacy()
        assertEquals("legacy-en", repository().list().single().profile.id)
        assertEquals("partial legacy write", base.readText())
        assertEquals(valid, backup.readText())
    }

    @Test
    fun damagedSlotIsNeverSilentlyReplacedAndDoesNotAffectOtherSlots() {
        legacy(Course.ENGLISH).writeText(Game(content, Course.ENGLISH).save())
        val repository = repository()
        repository.migrateLegacy()
        val valid = repository.create(Course.ENGLISH, "보존할 슬롯")
        val validBefore = file(valid.profile.id).readBytes()
        val recoverable = repository.create(Course.VIETNAMESE, "복구할 슬롯")
        val recoverableFile = file(recoverable.profile.id)
        recoverableFile.writeText(JSONObject(recoverableFile.readText()).put("campaign", JSONObject()).toString())
        val damaged = file("legacy-en").apply { writeText("bad record") }

        repository.migrateLegacy()
        val summaries = repository.list().associateBy { it.profile.id }
        assertEquals(2, summaries.size)
        assertNull(summaries.getValue(recoverable.profile.id).level)
        assertNull(repository.resume(recoverable.profile.id))
        assertNull(repository.resume("legacy-en"))
        repository.reset(recoverable.profile.id)
        assertEquals(recoverable.profile, repository.resume(recoverable.profile.id)!!.profile)
        assertEquals("bad record", damaged.readText())
        assertArrayEquals(validBefore, file(valid.profile.id).readBytes())
    }

    @Test
    fun failedCreationIsNotListedAndFailedResetDoesNotTouchStoredProgress() {
        val original = repository().create(Course.ENGLISH, "저장된 슬롯")
        val originalBytes = file(original.profile.id).readBytes()
        val failing = repository(object : LocalProfileFiles by disk {
            override fun write(file: File, data: String) { throw IOException("Simulated storage failure") }
        })
        assertThrows(IOException::class.java) { failing.create(Course.VIETNAMESE, "") }
        assertThrows(IOException::class.java) { failing.reset(original.profile.id) }
        assertEquals(listOf(original.profile), repository().list().map(LocalProfileSummary::profile))
        assertArrayEquals(originalBytes, file(original.profile.id).readBytes())
    }

    private fun startFirstQuiz(game: Game) {
        assertEquals(Action.MOVED, game.tap(Cell(3, 2)))
        assertEquals(Action.ENTERED, game.tap(Cell(4, 2)))
        assertEquals(Action.MOVED, game.tap(Cell(3, 7)))
        assertEquals(Action.HIT, game.tap(Cell(4, 7)))
        assertEquals(Action.BROKEN, game.tap(Cell(4, 7)))
        assertEquals(Action.MOVED, game.tap(Cell(4, 7)))
        assertEquals(Action.QUIZ, game.tap(Cell(5, 7)))
    }
}
