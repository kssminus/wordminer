package com.wordminer.prototype

import java.text.Normalizer
import java.util.Locale
import kotlin.random.Random

object QuizFactory {
    private val englishModes = listOf(
        QuestionMode.MEANING, QuestionMode.WORD, QuestionMode.LISTENING, QuestionMode.SPELLING,
    )
    private val vietnameseModes = listOf(
        QuestionMode.MEANING, QuestionMode.WORD, QuestionMode.LISTENING,
        QuestionMode.TONE_MARK, QuestionMode.TONE_LISTENING,
    )
    private val japaneseModes = listOf(QuestionMode.MEANING, QuestionMode.KANA_READING, QuestionMode.LISTENING, QuestionMode.WORD)
    private val chineseModes = listOf(QuestionMode.MEANING, QuestionMode.PINYIN_TONE, QuestionMode.LISTENING, QuestionMode.WORD)
    private val pinyinToneMarks = Regex("[\u0300\u0301\u0304\u030c]")
    private val pinyinToneNames = listOf("경성", "1성", "2성", "3성", "4성")
    private val whitespace = Regex("[\\s\\p{Z}]+")
    private val koreanTerm = Regex("[가-힣]+")
    private val sentence = Regex("[\\p{L}\\p{M}\\s]+")
    private val sentenceEnd = Regex("[.!?]+$")

    fun create(
        content: Content,
        course: Course,
        word: Word,
        level: Int,
        ordinal: Int,
        questionIndex: Int,
        seed: Int,
    ): Question {
        val random = Random(seed)
        if (ordinal == 0 && word.level == level) {
            return choiceQuestion(content, course, word, QuestionMode.MEANING, random)
        }

        val turn = ordinal + questionIndex
        val baseModes = when (course) {
            Course.ENGLISH -> englishModes
            Course.VIETNAMESE -> vietnameseModes
            Course.JAPANESE -> japaneseModes
            Course.CHINESE -> chineseModes
        }
        val baseMode = baseModes[Math.floorMod(turn, baseModes.size)]
        val options = mutableListOf(baseMode)
        if (course == Course.VIETNAMESE && level >= 6 && turn % 2 != 0) {
            if (word.situations.isNotEmpty()) options.add(QuestionMode.SITUATION)
            if (word.soundOptions.isNotEmpty()) options.add(QuestionMode.SOUND_LISTENING)
            if (level >= 11 && sentenceParts(word).isNotEmpty()) options.add(QuestionMode.ORDER)
            if (level >= 16 && word.level < level) options.add(QuestionMode.SPELLING)
        }

        return when (options.random(random)) {
            QuestionMode.TONE_MARK -> toneQuestion(word, QuestionMode.TONE_MARK, random)
            QuestionMode.TONE_LISTENING -> if (word.audioPath != null) {
                toneQuestion(word, QuestionMode.TONE_LISTENING, random)
                    ?: choiceQuestion(content, course, word, QuestionMode.LISTENING, random)
            } else null

            QuestionMode.SOUND_LISTENING -> if (word.audioPath != null) {
                Question(
                    word, QuestionMode.SOUND_LISTENING, "비슷한 소리 중 들은 단어를 고르세요.", word.text,
                    options = word.soundOptions.shuffled(random), timeMs = allottedTime(10),
                )
            } else null

            QuestionMode.SITUATION -> situationQuestion(word, random)
            QuestionMode.ORDER -> orderQuestion(word, random)
            QuestionMode.KANA_READING -> kanaQuestion(content, word, random)
            QuestionMode.PINYIN_TONE -> pinyinQuestion(word, random)
            QuestionMode.SPELLING -> if (word.audioPath != null) spellingQuestion(word, course) else null
            QuestionMode.WORD -> choiceQuestion(content, course, word, QuestionMode.WORD, random)
            QuestionMode.LISTENING -> if (word.audioPath != null) {
                choiceQuestion(content, course, word, QuestionMode.LISTENING, random)
            } else null

            QuestionMode.MEANING -> null
        } ?: choiceQuestion(content, course, word, QuestionMode.MEANING, random)
    }

    private fun kanaQuestion(content: Content, word: Word, random: Random): Question? {
        if (word.reading.isBlank() || !containsHan(word.text)) return null
        val choices = content.words(Course.JAPANESE).map { it.reading }.distinct()
            .filter { it.isNotBlank() && it != word.reading }.shuffled(random)
            .sortedBy { kotlin.math.abs(it.length - word.reading.length) }.take(3)
        if (choices.size < 3) return null
        return Question(word, QuestionMode.KANA_READING, "‘${word.text}’의 가나 읽기를 고르세요.", word.reading,
            options = (choices + word.reading).shuffled(random), timeMs = 24_000)
    }

    private fun containsHan(text: String): Boolean {
        // Android 8's ICU rejects the JVM regex alias \\p{IsHan} during quiz initialization.
        var offset = 0
        while (offset < text.length) {
            val codePoint = Character.codePointAt(text, offset)
            if (Character.UnicodeScript.of(codePoint) == Character.UnicodeScript.HAN) return true
            offset += Character.charCount(codePoint)
        }
        return false
    }

    private fun pinyinQuestion(word: Word, random: Random): Question? {
        val syllables = word.reading.split(' ')
        if (word.tones.isEmpty() || word.tones.size != syllables.size) return null
        val index = random.nextInt(word.tones.size)
        val syllable = nfc(Normalizer.normalize(syllables[index], Normalizer.Form.NFD).replace(pinyinToneMarks, ""))
        return Question(word, QuestionMode.PINYIN_TONE,
            "‘${word.text}’에서 ${index + 1}번째 음절 ‘$syllable’의 기본 성조는?",
            pinyinToneNames[word.tones[index]], options = pinyinToneNames.drop(1) + pinyinToneNames.first(), timeMs = 24_000)
    }

    fun normalizeAnswer(course: Course, input: String): String {
        val result = nfc(input).replace(whitespace, " ").trim().lowercase(Locale.ROOT)
            .replace('’', '\'')
        return if (course == Course.VIETNAMESE) result.replace('‐', '-').replace('‑', '-') else result
    }

    private fun choiceQuestion(
        content: Content,
        course: Course,
        word: Word,
        mode: QuestionMode,
        random: Random,
    ): Question {
        val reverse = mode == QuestionMode.WORD
        val answer = if (reverse) word.text else word.meaning
        val spelling = normalizeAnswer(course, word.text)
        val meaning = normalizeAnswer(course, word.meaning)
        val aliases = variants(word)
        val meaningTerms = koreanTerms(word.meaning)
        val usageTerms = koreanTerms(word.usage)
        val others = content.words(course).filter { other ->
            val otherSpelling = normalizeAnswer(course, other.text)
            other.id != word.id && otherSpelling != spelling &&
                (mode != QuestionMode.LISTENING || word.reading.isBlank() || other.reading != word.reading) &&
                normalizeAnswer(course, other.meaning) != meaning &&
                when (course) {
                    Course.ENGLISH, Course.JAPANESE, Course.CHINESE ->
                        meaningTerms.none { term -> term.length >= 2 && term in other.meaning }
                    Course.VIETNAMESE -> {
                        val otherMeaning = koreanTerms(other.meaning)
                        val otherUsage = koreanTerms(other.usage)
                        (!reverse || otherSpelling !in aliases) &&
                            meaningTerms.intersect(otherMeaning + otherUsage).isEmpty() &&
                            otherMeaning.intersect(usageTerms).isEmpty()
                    }
                }
        }.shuffled(random).sortedByDescending { it.pos == word.pos }
        val distractors = others.map { if (reverse) it.text else it.meaning }
            .distinctBy { normalizeAnswer(course, it) }.take(3)
        val options = (listOf(answer) + distractors).shuffled(random)
        val prompt = when (mode) {
            QuestionMode.WORD -> "‘${word.meaning}’에 해당하는 ${course.label} 표현을 고르세요."
            QuestionMode.LISTENING -> "발음을 듣고 맞는 뜻을 고르세요."
            else -> "‘${word.text}’의 뜻은 무엇인가요?"
        }
        val extraSeconds = ((prompt.length + options.sumOf { it.length } - 48).coerceAtLeast(0) + 11) / 12
        val baseSeconds = if (mode == QuestionMode.LISTENING) 7 else 5
        return Question(word, mode, prompt, answer, options, timeMs = allottedTime(baseSeconds + extraSeconds.coerceAtMost(5)))
    }

    private fun koreanTerms(text: String): Set<String> = koreanTerm.findAll(text).map { it.value }.toSet()

    private fun spellingQuestion(word: Word, course: Course): Question {
        val vietnamese = course == Course.VIETNAMESE
        val prompt = if (vietnamese) "발음을 듣고 성조 부호까지 입력하세요."
        else "발음을 듣고 영어 단어의 철자를 입력하세요."
        return Question(word, QuestionMode.SPELLING, prompt, word.text, timeMs = allottedTime(if (vietnamese) 20 else 12))
    }

    private fun situationQuestion(word: Word, random: Random): Question {
        val situation = word.situations.random(random)
        return Question(
            word, QuestionMode.SITUATION, situation.prompt, word.text,
            options = situation.options.shuffled(random), timeMs = allottedTime(16), explanation = situation.explanation,
        )
    }

    private fun sentenceParts(word: Word): List<String> {
        if (word.translation.isBlank()) return emptyList()
        val example = nfc(word.example).trim().replace(sentenceEnd, "")
        if (!sentence.matches(example)) return emptyList()
        val parts = example.split(whitespace)
        val target = normalizeAnswer(Course.VIETNAMESE, word.text).split(' ')
        val lowercaseParts = parts.map { normalizeAnswer(Course.VIETNAMESE, it) }
        val start = parts.indices.firstOrNull { index ->
            target.indices.all { offset -> lowercaseParts.getOrNull(index + offset) == target[offset] }
        } ?: return emptyList()
        val end = start + target.size
        val tokens = parts.take(start) + parts.subList(start, end).joinToString(" ") + parts.drop(end)
        return tokens.takeIf { it.size in 3..7 && it.map { token -> token.lowercase(Locale.ROOT) }.distinct().size >= 3 }
            .orEmpty()
    }

    private fun orderQuestion(word: Word, random: Random): Question {
        val parts = sentenceParts(word)
        val correct = parts.joinToString(" ")
        val shuffled = parts.shuffled(random)
        val tokens = if (shuffled != parts) shuffled else shuffled.drop(1) + shuffled.first()
        return Question(
            word, QuestionMode.ORDER, "학습 카드의 예문 순서대로 배열하세요.\n${word.translation}", correct,
            tokens = tokens, timeMs = allottedTime(20),
        )
    }

    // Tone placement and starter variants follow vietnamese-quiz.js.
    private val toneMarks = mapOf(
        "ngang" to "", "huyền" to "\u0300", "sắc" to "\u0301", "hỏi" to "\u0309", "ngã" to "\u0303", "nặng" to "\u0323",
    )
    private val toneNames = toneMarks.entries.associate { (name, mark) -> mark to name }
    private val tonePattern = Regex("[\u0300\u0301\u0309\u0303\u0323]")
    private val combiningMarks = Regex("\\p{M}")
    private val syllablePattern = Regex(
        "(ngh|ch|gh|gi|kh|ng|nh|ph|qu|th|tr|[bcdđghklmnrstvx])?([aăâeêioôơuưy]+)(ch|ng|nh|[cmnpt])?",
        RegexOption.IGNORE_CASE,
    )
    private val vowel = Regex("[aăâeêioôơuưy]", RegexOption.IGNORE_CASE)
    private val toneOnFirst = Regex("[aăâeêioôơuưy]|ai|ao|au|ay|âu|ây|eo|êu|ia|iu|oi|ôi|ơi|ua|ui|ưa|ưi|ưu|ya")
    private val toneOnSecond = Regex("iêu?|oa[iouy]?|oă|oeo?|oo|uây?|uê|uôi?|uơ|uy[au]?|ươ[iu]?|yêu?")
    private val checkedEnding = setOf("c", "p", "t", "ch")
    private val checkedTones = setOf("sắc", "nặng")
    private val southernMergedTones = setOf("hỏi", "ngã")
    private val starterVariants = mapOf(
        "chao" to listOf("ngang", "huyền", "sắc", "hỏi"),
        "cam" to listOf("ngang", "huyền", "hỏi", "nặng"),
        "lôi" to listOf("ngang", "huyền", "sắc", "ngã", "nặng"),
        "tôi" to listOf("ngang", "huyền", "sắc", "nặng"),
        "la" to listOf("ngang", "huyền", "sắc", "hỏi", "nặng"),
        "ban" to listOf("ngang", "huyền", "sắc", "hỏi", "nặng"),
        "co" to listOf("ngang", "huyền", "sắc", "hỏi", "nặng"),
        "không" to listOf("ngang", "sắc", "hỏi"),
        "muôn" to listOf("ngang", "sắc", "nặng"),
        "ăn" to listOf("ngang", "huyền", "sắc"),
        "uông" to listOf("ngang", "sắc", "hỏi"),
        "nươc" to listOf("sắc", "nặng"),
        "môt" to listOf("sắc", "nặng"),
        "hai" to listOf("ngang", "huyền", "sắc", "hỏi", "nặng"),
        "nhiêu" to listOf("ngang", "huyền", "ngã"),
    )
    private fun variants(word: Word): Set<String> = word.variants.mapTo(mutableSetOf()) {
        normalizeAnswer(Course.VIETNAMESE, it)
    }.apply {
        if (word.id == "bo") add("ba") // Southern form for “father.”
    }

    private data class ToneTarget(
        val index: Int,
        val base: String,
        val tone: String,
        val curated: Boolean,
        val distractors: List<String>,
    )

    private fun nfc(text: String): String = Normalizer.normalize(text, Normalizer.Form.NFC)

    private fun toneTarget(index: Int, syllable: String, listening: Boolean): ToneTarget? {
        val decomposed = Normalizer.normalize(syllable, Normalizer.Form.NFD)
        val marks = tonePattern.findAll(decomposed).toList()
        if (marks.size > 1) return null
        val base = nfc(decomposed.replace(tonePattern, ""))
        val match = syllablePattern.matchEntire(base) ?: return null
        val (onset, vowels, ending) = match.destructured
        val nucleus = vowels.lowercase(Locale.ROOT)
        val vowelIndex = when {
            toneOnFirst.matches(nucleus) -> 0
            toneOnSecond.matches(nucleus) -> 1
            nucleus == "uyê" -> 2
            else -> return null
        }
        val mark = marks.firstOrNull()
        val tone = toneNames.getValue(mark?.value.orEmpty())
        val markIndex = mark?.let { decomposed.take(it.range.first).replace(combiningMarks, "").length - 1 }
            ?: onset.length + vowelIndex
        if (!vowel.matches(base.getOrNull(markIndex)?.toString().orEmpty())) return null

        val allowedTones = if (ending.lowercase(Locale.ROOT) in checkedEnding) checkedTones else toneMarks.keys
        if (tone !in allowedTones) return null
        val curated = starterVariants[base.lowercase(Locale.ROOT)]
        val distractors = (curated ?: allowedTones).filter { candidate ->
            candidate != tone && candidate in allowedTones &&
                !(listening && tone in southernMergedTones && candidate in southernMergedTones)
        }.map { candidate ->
            nfc(base.take(markIndex + 1) + toneMarks.getValue(candidate) + base.drop(markIndex + 1))
        }
        return ToneTarget(index, base, tone, curated != null, distractors)
    }

    private fun toneQuestion(word: Word, mode: QuestionMode, random: Random): Question? {
        val listening = mode == QuestionMode.TONE_LISTENING
        val syllables = nfc(word.text).split(whitespace)
        val target = syllables.mapIndexedNotNull { index, syllable -> toneTarget(index, syllable, listening) }
            .filter { it.distractors.isNotEmpty() }
            .maxWithOrNull(compareBy<ToneTarget> { minOf(2, it.distractors.size) }
                .thenBy { it.curated }.thenBy { it.tone != "ngang" }) ?: return null
        val aliases = variants(word)
        val distractors = target.distractors.shuffled(random).map { replacement ->
            syllables.toMutableList().apply { this[target.index] = replacement }.joinToString(" ")
        }.filter { normalizeAnswer(Course.VIETNAMESE, it) !in aliases }.take(2)
        if (distractors.isEmpty()) return null
        val prompt = if (listening) "베트남어를 듣고 올바른 표기를 고르세요."
        else "성조 부호를 뺀 음절 ‘${target.base}’를 단서로 ‘${word.meaning}’의 올바른 표기를 고르세요."
        return Question(word, mode, prompt, word.text, (listOf(word.text) + distractors).shuffled(random), timeMs = allottedTime(10))
    }

    private fun allottedTime(originalSeconds: Int) = originalSeconds * 2_000L
}
