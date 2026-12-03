package com.wordminer.prototype

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.Locale

internal const val AUDIO_LOG_TAG = "WordMinerAudio"

internal class GameAudio(private val context: Context) : AutoCloseable {
    private val manager = context.getSystemService(AudioManager::class.java)
    private val speechAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_GAME)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val soundPool = SoundPool.Builder().setMaxStreams(5).setAudioAttributes(
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build(),
    ).build()
    private val sounds = mutableMapOf<String, Int>()
    private val loaded = mutableSetOf<Int>()
    private val effectsHandler = Handler(Looper.getMainLooper())
    private val playReward = Runnable { reward() }
    private val exampleSpeech = ExampleSpeech(context, speechAttributes)
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var completion: ((Boolean) -> Unit)? = null
    private var step = 0

    init {
        soundPool.setOnLoadCompleteListener { _, id, status -> if (status == 0) loaded.add(id) }
        val names = listOf("mining_hit", "mining_break", "ore_pickup", "ui_click", "answer_correct", "answer_wrong") +
            (1..3).flatMap { listOf("footstep_stone_0$it", "footstep_gravel_0$it") }
        for (name in names) {
            runCatching { context.assets.openFd("sfx/$name.wav").use { sounds[name] = soundPool.load(it, 1) } }
        }
    }

    fun effect(action: Action, inMine: Boolean) {
        when (action) {
            Action.MOVED -> {
                val terrain = if (inMine) "stone" else "gravel"
                cue("footstep_${terrain}_0${step++ % 3 + 1}", 0.48f)
            }
            Action.HIT, Action.QUIZ -> cue("mining_hit", 0.64f)
            Action.BROKEN -> cue("mining_break", 0.72f)
            else -> Unit
        }
    }

    fun reward() = cue("ore_pickup", 0.68f)

    fun button() = cue("ui_click", 0.42f)

    fun answer(correct: Boolean, awardedOre: Boolean) {
        cue(if (correct) "answer_correct" else "answer_wrong", 0.74f)
        if (awardedOre) {
            // Let the short correct-answer cue finish before playing the pickup.
            effectsHandler.postDelayed(playReward, 190L)
        }
    }

    private fun cue(name: String, volume: Float) {
        val id = sounds[name] ?: return
        if (id in loaded) {
            val stream = soundPool.play(id, volume, volume, 1, 0, 1f)
            if (Log.isLoggable(AUDIO_LOG_TAG, Log.DEBUG)) {
                Log.d(AUDIO_LOG_TAG, "$name stream=$stream")
            }
        }
    }

    fun speak(path: String?, onResult: (Boolean) -> Unit = {}) {
        stopSpeech()
        if (path == null) {
            onResult(false)
            return
        }
        val media = MediaPlayer()
        player = media
        completion = onResult
        try {
            media.setAudioAttributes(speechAttributes)
            context.assets.openFd(path).use { fd ->
                media.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
            }
            media.setOnPreparedListener { prepared ->
                if (player === prepared) {
                    val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                        .setAudioAttributes(speechAttributes)
                        .setOnAudioFocusChangeListener { change ->
                            val interrupted = change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
                            if (interrupted && player === prepared) {
                                finishSpeech(prepared, false)
                            }
                        }
                        .build()
                    focus = request
                    if (manager.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                        runCatching { prepared.start() }.onFailure { finishSpeech(prepared, false) }
                    } else finishSpeech(prepared, false)
                }
            }
            media.setOnCompletionListener { finishSpeech(it, true) }
            media.setOnErrorListener { failed, _, _ ->
                finishSpeech(failed, false)
                true
            }
            media.prepareAsync()
        } catch (_: Exception) {
            finishSpeech(media, false)
        }
    }

    fun speakExample(text: String, course: Course, onResult: (Boolean) -> Unit) {
        stopSpeech()
        exampleSpeech.speak(text, Locale.forLanguageTag(course.locale), onResult)
    }

    private fun finishSpeech(media: MediaPlayer, played: Boolean) {
        if (player !== media) return
        val callback = completion
        stopSpeech()
        callback?.invoke(played)
    }

    fun stopSpeech() {
        exampleSpeech.stop()
        val oldPlayer = player
        player = null
        completion = null
        oldPlayer?.release()
        focus?.let(manager::abandonAudioFocusRequest)
        focus = null
    }

    fun pause() {
        effectsHandler.removeCallbacks(playReward)
        stopSpeech()
    }

    override fun close() {
        pause()
        exampleSpeech.close()
        soundPool.release()
    }
}
