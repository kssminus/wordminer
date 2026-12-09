package com.wordminer.prototype

import android.content.res.AssetManager
import org.json.JSONArray
import org.json.JSONObject

object ContentLoader {
    fun load(assets: AssetManager): Content {
        return assets.open("content.json").bufferedReader(Charsets.UTF_8).use {
            decode(JSONObject(it.readText()))
        }
    }

    internal fun decode(json: JSONObject): Content {
        val ores = json.getJSONObject("ores")
        val curriculum = json.getJSONObject("curriculum")

        return Content(
            villages = json.getJSONArray("villages").read { index ->
                val village = getJSONObject(index)
                Village(
                    name = village.getString("name"),
                    mines = village.getJSONArray("mines").read { site ->
                        val mine = getJSONObject(site)
                        Mine(
                            name = mine.getString("name"),
                            topics = mine.optJSONObject("topics")?.let { topics ->
                                Course.entries.associateWith { topics.optString(it.key) }
                            }.orEmpty(),
                            rows = mine.getJSONArray("rows").read { getString(it) },
                            veinTargets = mine.getJSONArray("veinTargets").read { getInt(it) },
                            pacedRows = mine.getJSONArray("pacedRows").read { getString(it) },
                            pacedVeinTargets = mine.getJSONArray("pacedVeinTargets").read { getInt(it) },
                        )
                    },
                )
            },
            ores = ores.keys().asSequence().associate { tile ->
                val ore = ores.getJSONObject(tile)
                val quizMin = ore.getInt("quizMin")
                val quizMax = ore.getInt("quizMax")
                require(quizMin > 0 && quizMax >= quizMin)
                tile.single() to Ore(
                    name = ore.getString("name"),
                    value = ore.getInt("value"),
                    hardness = ore.getInt("hardness"),
                    frame = ore.getInt("frame"),
                    quizMin = quizMin,
                    quizMax = quizMax,
                )
            },
            pickaxes = readGear(json.getJSONArray("pickaxes")),
            boots = readGear(json.getJSONArray("boots")),
            curriculum = Course.entries.filter { curriculum.has(it.key) }
                .associateWith { readWords(curriculum.getJSONArray(it.key)) },
            toneSamples = readWords(json.getJSONArray("toneSamples")),
        )
    }

    private fun readGear(items: JSONArray): List<Gear> = items.read { index ->
        val item = getJSONObject(index)
        Gear(
            name = item.getString("name"),
            price = item.getInt("price"),
            requiresTool = item.optInt("requiresTool", 1),
            speed = item.optInt("speed", 50),
        )
    }

    private fun readWords(items: JSONArray): List<Word> = items.read { index ->
        val word = getJSONObject(index)
        Word(
            id = word.getString("id"),
            level = word.getInt("level"),
            text = word.getString("text"),
            pos = word.getString("pos"),
            meaning = word.getString("meaning"),
            example = word.getString("example"),
            translation = word.optString("translation"),
            usage = word.optString("usage"),
            reading = word.optString("reading"),
            tones = word.optJSONArray("tones")?.read { getInt(it) }.orEmpty(),
            variants = word.optJSONArray("variants")?.read { getString(it) }.orEmpty(),
            soundOptions = word.optJSONArray("soundOptions")?.read { getString(it) }.orEmpty(),
            toneLabels = word.optJSONArray("toneLabels")?.read { toneIndex ->
                val tone = getJSONObject(toneIndex)
                Tone(tone.getString("syllable"), tone.getString("name"))
            }.orEmpty(),
            audioPath = if (word.isNull("audioPath")) null else word.getString("audioPath"),
            exampleAudioPath = if (word.isNull("exampleAudioPath")) null else word.getString("exampleAudioPath"),
            situations = word.optJSONArray("situations")?.read { situationIndex ->
                val situation = getJSONObject(situationIndex)
                Situation(
                    prompt = situation.getString("prompt"),
                    options = situation.getJSONArray("options").read { getString(it) },
                    explanation = situation.getString("explanation"),
                )
            }.orEmpty(),
        )
    }

    private fun <T> JSONArray.read(element: JSONArray.(Int) -> T): List<T> =
        List(length()) { index -> element(index) }
}
