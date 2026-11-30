package com.example.reading_sanctuary_app

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class VoiceoverSpeech(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var initialized = false
    private var pending: Render? = null
    private var waiting: Pair<MethodCall, MethodChannel.Result>? = null

    private data class Render(
        val id: String,
        val file: File,
        val result: MethodChannel.Result
    )

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "cancel") {
            engine?.stop()
            pending?.let { finish(it.id, false) }
            waiting?.second?.error("CANCELED", "Voiceover was canceled.", null)
            waiting = null
            result.success(null)
            return
        }
        if (call.method != "voices" && call.method != "render") {
            result.notImplemented()
            return
        }
        if (initialized) {
            dispatch(call, result)
            return
        }
        if (waiting != null) {
            result.error("BUSY", "The speech engine is starting.", null)
            return
        }
        waiting = call to result
        if (engine != null) return
        engine = TextToSpeech(context.applicationContext) { status ->
            main.post {
                val request = waiting
                waiting = null
                if (engine == null) return@post
                initialized = status == TextToSpeech.SUCCESS
                if (!initialized) {
                    engine?.shutdown()
                    engine = null
                    request?.second?.error("ENGINE", "Enable an Android speech engine.", null)
                } else if (request != null) {
                    dispatch(request.first, request.second)
                }
            }
        }
    }

    private fun dispatch(call: MethodCall, result: MethodChannel.Result) {
        val speech = engine ?: return result.error("ENGINE", "Speech engine unavailable.", null)
        if (call.method == "voices") {
            result.success(speech.voices.orEmpty().sortedBy { it.locale.toLanguageTag() }.map {
                mapOf(
                    "id" to it.name,
                    "locale" to it.locale.toLanguageTag(),
                    "language" to it.locale.displayLanguage,
                    "accent" to it.locale.displayCountry,
                    "network" to it.isNetworkConnectionRequired
                )
            })
            return
        }
        if (pending != null) return result.error("BUSY", "A block is rendering.", null)
        val text = call.argument<String>("text").orEmpty()
        if (text.isBlank() || text.length > TextToSpeech.getMaxSpeechInputLength()) {
            return result.error("TEXT", "Enter a shorter narration block.", null)
        }
        val voiceId = call.argument<String>("voice")
        val voice = if (voiceId == null) speech.defaultVoice else speech.voices.orEmpty().find { it.name == voiceId }
        if (voice == null || speech.setVoice(voice) != TextToSpeech.SUCCESS) {
            return result.error("VOICE", "This voice is unavailable. Choose another Android voice.", null)
        }
        speech.setPitch((call.argument<Double>("pitch") ?: 1.0).toFloat())
        speech.setSpeechRate((call.argument<Double>("speed") ?: 1.0).toFloat())
        val file = try {
            File.createTempFile("voiceover-", ".wav", context.cacheDir)
        } catch (error: Exception) {
            return result.error("FILE", error.message, null)
        }
        val job = Render(UUID.randomUUID().toString(), file, result)
        pending = job
        speech.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) {}
            override fun onDone(id: String) { main.post { finish(id, true) } }
            @Deprecated("Deprecated in Java")
            override fun onError(id: String) { main.post { finish(id, false) } }
            override fun onError(id: String, errorCode: Int) { main.post { finish(id, false) } }
        })
        if (speech.synthesizeToFile(text, Bundle(), file, job.id) != TextToSpeech.SUCCESS) {
            finish(job.id, false)
        }
        main.postDelayed({
            if (pending?.id == job.id) {
                speech.stop()
                finish(job.id, false)
            }
        }, 60_000)
    }

    private fun finish(id: String, success: Boolean) {
        val job = pending?.takeIf { it.id == id } ?: return
        pending = null
        if (success && job.file.length() in 45..20_000_000) {
            job.result.success(job.file.absolutePath)
        } else {
            job.file.delete()
            job.result.error("SPEECH", "This voice could not generate audio.", null)
        }
    }

    fun close() {
        engine?.stop()
        pending?.let { finish(it.id, false) }
        waiting?.second?.error("CANCELED", "Voiceover session ended.", null)
        waiting = null
        engine?.shutdown()
        engine = null
        initialized = false
    }
}

