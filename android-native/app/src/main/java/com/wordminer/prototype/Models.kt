package com.wordminer.prototype

enum class Course(val key: String, val label: String, val locale: String) {
    ENGLISH("en", "영어", "en-US"),
    VIETNAMESE("vi", "베트남어", "vi-VN"),
    JAPANESE("ja", "일본어", "ja-JP"),
    CHINESE("zh", "중국어", "zh-CN");

    val pronunciationRate: Float get() = if (this == VIETNAMESE) 0.75f else 1f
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
    val reading: String = "",
    val tones: List<Int> = emptyList(),
)

data class Mine(
    val name: String,
    val topics: Map<Course, String>,
    val rows: List<String>,
    val veinTargets: List<Int>,
    val pacedRows: List<String> = rows,
    val pacedVeinTargets: List<Int> = veinTargets,
) {
    internal fun withPacing(): Mine = copy(rows = pacedRows, veinTargets = pacedVeinTargets)
}

data class Village(val name: String, val mines: List<Mine>)

data class Ore(
    val name: String,
    val value: Int,
    val hardness: Int,
    val frame: Int,
    val quizMin: Int = 3,
    val quizMax: Int = quizMin,
) {
    internal fun questionCount(mineNumber: Int, tileIndex: Int): Int {
        val hash = (mineNumber * 73_856_093) xor (tileIndex * 19_349_663)
        return quizMin + ((hash xor (hash ushr 16)) ushr 1) % (quizMax - quizMin + 1)
    }
}

data class Gear(
    val name: String,
    val price: Int,
    val requiresTool: Int = 1,
    val speed: Int = 50,
)

data class BagGear(val name: String, val capacity: Int, val price: Int, val description: String)

val bagCatalog = listOf(
    BagGear("기본 천 가방", 12, 0, "가벼운 천으로 만든 초보 광부의 가방"),
    BagGear("가죽 가방", 24, 40, "두꺼운 가죽으로 보강한 가방"),
    BagGear("탐사 배낭", 40, 120, "넓은 주머니가 달린 탐사용 배낭"),
    BagGear("광부의 대형 배낭", 64, 300, "장거리 탐험을 위한 대형 배낭"),
    BagGear("심층 운반 배낭", 96, 650, "무거운 광석도 넉넉히 담는 운반용 배낭"),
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
    val availableCourses: List<Course> get() = Course.entries.filter(curriculum::containsKey)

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

enum class Action { NONE, MOVED, HIT, BROKEN, SHOP, QUIZ, BAG_FULL, ENTERED, EXITED, TRAVELLED }
enum class AnswerResult { NEXT, FAILED, BONUS_OFFER, FINISHED }
enum class MineStatus { LOCKED, OPEN, CLEARED }

data class MiningRound(val level: Int, val plan: List<Word>, val bonus: Boolean, val ordinal: Int, val ore: Ore) {
    internal fun questionTitle(index: Int): String {
        val activity = if (bonus) "추가 채광" else "채광"
        return "${ore.name} 광맥 $activity · ${index + 1}/${plan.size}"
    }
}
data class LevelProgress(val earned: Int, val required: Int)
data class WordStats(val attempts: Int, val correct: Int, val reviewStage: Int = 0)

enum class QuestionMode { MEANING, WORD, LISTENING, TONE_MARK, TONE_LISTENING, SOUND_LISTENING, SPELLING, ORDER, SITUATION, KANA_READING, PINYIN_TONE }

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
