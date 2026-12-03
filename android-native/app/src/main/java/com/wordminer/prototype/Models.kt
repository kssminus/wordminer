package com.wordminer.prototype

enum class Course(val key: String, val label: String, val locale: String) {
    ENGLISH("en", "영어", "en-US"),
    VIETNAMESE("vi", "베트남어", "vi-VN")
}

data class Cell(val x: Int, val y: Int) {
    fun offset(dx: Int, dy: Int): Cell = Cell(x + dx, y + dy)
}

data class Tone(val syllable: String, val name: String)

data class Situation(
    val prompt: String,
    val options: List<String>,
    val explanation: String,
)

data class Word(
    val id: String,
    val level: Int,
    val text: String,
    val pos: String,
    val meaning: String,
    val example: String,
    val translation: String = "",
    val usage: String = "",
    val toneLabels: List<Tone> = emptyList(),
    val audioPath: String? = null,
    val situations: List<Situation> = emptyList(),
    val variants: List<String> = emptyList(),
    val soundOptions: List<String> = emptyList(),
    val exampleAudioPath: String? = null,
)

data class Mine(
    val name: String,
    val vietnameseTopic: String,
    val rows: List<String>,
    val veinTargets: List<Int>,
)

data class Village(val name: String, val mines: List<Mine>)

data class Ore(
    val name: String,
    val value: Int,
    val hardness: Int,
    val frame: Int,
)

data class Gear(
    val name: String,
    val price: Int,
    val requiresTool: Int = 1,
    val speed: Int = 50,
)

data class Content(
    val villages: List<Village>,
    val ores: Map<Char, Ore>,
    val pickaxes: List<Gear>,
    val boots: List<Gear>,
    val curriculum: Map<Course, List<Word>>,
    val toneSamples: List<Word>,
) {
    private val lessons = curriculum.mapValues { (_, words) -> words.groupBy(Word::level) }

    fun words(course: Course): List<Word> = curriculum.getValue(course)
    fun lesson(course: Course, level: Int): List<Word> = lessons.getValue(course)[level].orEmpty()

    fun villagesFor(course: Course): List<Village> {
        var remainingLevels = words(course).last().level
        return buildList {
            for (village in villages) {
                if (remainingLevels == 0) break
                val accessible = village.mines.takeWhile { mine ->
                    val fits = mine.veinTargets.size <= remainingLevels
                    if (fits) remainingLevels -= mine.veinTargets.size
                    fits
                }
                check(accessible.isNotEmpty())
                add(Village(village.name, accessible))
            }
            check(remainingLevels == 0)
        }
    }
}

enum class Action { NONE, MOVED, HIT, BROKEN, SHOP, QUIZ, ENTERED, EXITED, TRAVELLED }
enum class AnswerResult { NEXT, FAILED, BONUS_OFFER, FINISHED }
enum class MineStatus { LOCKED, OPEN, CLEARED }

data class MiningRound(val level: Int, val plan: List<Word>, val bonus: Boolean, val ordinal: Int)
data class LevelProgress(val earned: Int, val required: Int)
data class WordStats(val attempts: Int, val correct: Int, val reviewStage: Int = 0)

enum class QuestionMode { MEANING, WORD, LISTENING, TONE_MARK, TONE_LISTENING, SOUND_LISTENING, SPELLING, ORDER, SITUATION }

data class Question(
    val word: Word,
    val mode: QuestionMode,
    val prompt: String,
    val correct: String,
    val options: List<String> = emptyList(),
    val tokens: List<String> = emptyList(),
    val timeMs: Long,
    val explanation: String = "",
) {
    val playsAudio: Boolean get() = when (mode) {
        QuestionMode.LISTENING, QuestionMode.TONE_LISTENING, QuestionMode.SOUND_LISTENING, QuestionMode.SPELLING -> true
        else -> false
    }
}
