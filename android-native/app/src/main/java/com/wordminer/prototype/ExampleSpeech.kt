package com.wordminer.prototype

import android.content.Context
import android.media.AudioAttributes
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Log
import java.util.Locale

internal class ExampleSpeech(
    private val context: Context,
    private val attributes: AudioAttributes,
) : AutoCloseable {
    private data class Request(val id: String, val text: String, val locale: Locale, val rate: Float, val result: (Boolean) -> Unit)

    private val handler = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var ready = false
    private var generation = 0
    private var request: Request? = null

    fun speak(text: String, locale: Locale, rate: Float, result: (Boolean) -> Unit) {
        stop()
        request = Request("example-${++generation}", text, locale, rate, result)
        val current = engine
        if (current == null) {
            // Some engines report initialization failure synchronously in the constructor.
            engine = TextToSpeech(context.applicationContext) { status ->
                handler.post { onInitialized(status) }
            }
        } else if (ready) {
            play(current)
        }
    }

    private fun onInitialized(status: Int) {
        val current = engine ?: return
        if (status != TextToSpeech.SUCCESS) {
            current.shutdown()
            engine = null
            request?.let { finish(it.id, false) }
            return
        }
        current.setAudioAttributes(attributes)
        current.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String) = Unit
            override fun onDone(utteranceId: String) = dispatchResult(utteranceId, true)
            @Deprecated("Legacy TextToSpeech engines use this callback")
            override fun onError(utteranceId: String) = dispatchResult(utteranceId, false)
            @Suppress("OVERRIDE_DEPRECATION")
            override fun onError(utteranceId: String, errorCode: Int) = dispatchResult(utteranceId, false)
        })
        ready = true
        play(current)
    }

    private fun play(current: TextToSpeech) {
        val active = request ?: return
        val localVoice = current.voices.orEmpty().asSequence().filter { voice ->
            voice.locale.language == active.locale.language && !voice.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in voice.features.orEmpty()
        }.maxWithOrNull(compareBy<Voice> { it.locale.country == active.locale.country }.thenBy { it.quality })
        val supported = if (localVoice != null) current.setVoice(localVoice) == TextToSpeech.SUCCESS
        else current.setLanguage(active.locale) >= TextToSpeech.LANG_AVAILABLE
        if (supported) current.setSpeechRate(active.rate)
        if (!supported || current.speak(active.text, TextToSpeech.QUEUE_FLUSH, null, active.id) != TextToSpeech.SUCCESS) {
            finish(active.id, false)
        }
    }

    private fun dispatchResult(id: String, success: Boolean) {
        handler.post { finish(id, success) }
    }

    private fun finish(id: String, success: Boolean) {
        val active = request?.takeIf { it.id == id } ?: return
        request = null
        if (Log.isLoggable(AUDIO_LOG_TAG, Log.DEBUG)) {
            Log.d(AUDIO_LOG_TAG, "example ${active.locale.toLanguageTag()} completed=$success")
        }
        active.result(success)
    }

    fun stop() {
        request = null
        if (ready) engine?.stop()
    }

    override fun close() {
        stop()
        engine?.shutdown()
        engine = null
        ready = false
        handler.removeCallbacksAndMessages(null)
    }
}
