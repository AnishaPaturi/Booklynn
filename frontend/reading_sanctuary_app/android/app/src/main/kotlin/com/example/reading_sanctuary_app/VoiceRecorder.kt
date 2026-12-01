package com.example.reading_sanctuary_app

import android.app.Activity
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import java.util.concurrent.ArrayBlockingQueue

class VoiceRecorder(private val activity: Activity, private val sendEvent: (String, Any?) -> Unit) {
    companion object {
        private const val RATE = 16000
    }

    private val main = Handler(Looper.getMainLooper())
    private var current: Session? = null

    private class Session(val file: File, val mic: AudioRecord) {
        val chunks = ArrayBlockingQueue<ByteArray>(48)
        @Volatile var recording = true
        @Volatile var paused = false
        val micLock = Any()
        @Volatile var feeding = true
        var recognition: SpeechRecognizer? = null
        @Volatile var readEnd: ParcelFileDescriptor? = null
        @Volatile var discard = false
        var stop: MethodChannel.Result? = null
        var audioSaved = false
        var recognitionDone = false
        var audioError: String? = null
        var speechError: String? = null
        val segments = mutableListOf<String>()
        var partial = ""
        var audioBytes = 0L
    }

    @android.annotation.SuppressLint("MissingPermission")
    fun start(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.error("UNSUPPORTED", "Voice Recorder requires Android 13 or newer.", null)
            return
        }
        if (current != null) {
            result.error("BUSY", "A recording is already active.", null)
            return
        }
        val size = AudioRecord.getMinBufferSize(
            RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        if (size <= 0) {
            result.error("MIC", "This device could not start the microphone.", null)
            return
        }
        val mic = try {
            AudioRecord(MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(size, RATE))
        } catch (error: Exception) {
            result.error("MIC", error.message, null)
            return
        }
        try {
            mic.startRecording()
            check(mic.recordingState == AudioRecord.RECORDSTATE_RECORDING)
        } catch (error: Exception) {
            mic.release()
            result.error("MIC", "Check microphone permission and try again.", null)
            return
        }
        val root = File(activity.filesDir, "voice-recordings")
        root.mkdirs()
        val session = Session(File(root, "${UUID.randomUUID()}.wav"), mic)
        current = session
        try {
            startRecognition(session)
        } catch (_: Exception) {
            speechFinished(session, "Speech recognition is unavailable. Audio will still be saved.")
        }

        Thread({
            try {
                RandomAccessFile(session.file, "rw").use { output ->
                    output.write(ByteArray(44))
                    val buffer = ByteArray(3200)
                    while (session.recording) {
                        synchronized(session.micLock) {
                            if (!session.paused && session.recording) {
                                val count = mic.read(buffer, 0, buffer.size, AudioRecord.READ_NON_BLOCKING)
                                check(count >= 0) { "The microphone stopped recording." }
                                if (count > 0) {
                                    output.write(buffer, 0, count)
                                    session.audioBytes += count
                                    if (session.feeding && !session.chunks.offer(buffer.copyOf(count))) {
                                        session.feeding = false
                                        main.post { speechFinished(session, "Live transcription stopped. Audio continued recording.") }
                                    }
                                }
                            }
                        }
                        Thread.sleep(20)
                    }
                    output.seek(0)
                    output.write(wavHeader(session.audioBytes))
                }
            } catch (error: Exception) {
                session.audioError = error.message ?: "Couldn't save the recording."
            } finally {
                session.recording = false
                mic.release()
                if (session.discard) session.file.delete()
                main.post {
                    session.audioSaved = true
                    if (session.discard) session.file.delete()
                    if (session.audioError != null && current == session) {
                        sendEvent("recordingInterrupted", session.audioError)
                    }
                    finishIfReady(session)
                }
            }
        }, "Booklynn-voice-recording").start()
        result.success(null)
    }

    @android.annotation.TargetApi(33)
    private fun startRecognition(session: Session) {
        check(SpeechRecognizer.isRecognitionAvailable(activity) ||
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity))
        val recognizer = if (SpeechRecognizer.isOnDeviceRecognitionAvailable(activity))
            SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        else SpeechRecognizer.createSpeechRecognizer(activity)
        session.recognition = recognizer
        val firstSegment = session.segments.size
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
            override fun onError(error: Int) {
                speechFinished(session, "The device speech engine stopped transcribing (error $error). Audio will still be saved.")
            }
            override fun onPartialResults(results: Bundle?) {
                if (session.recognitionDone) return
                session.partial = words(results)
                publish(session)
            }
            override fun onSegmentResults(results: Bundle) {
                if (session.recognitionDone) return
                words(results).takeIf { it.isNotBlank() }?.let { session.segments.add(it) }
                session.partial = ""
                publish(session)
            }
            override fun onResults(results: Bundle?) {
                if (session.recognitionDone) return
                val final = words(results)
                if (session.segments.size == firstSegment && final.isNotBlank()) session.segments.add(final)
                session.partial = ""
                speechFinished(session, if (session.recording)
                    "The speech engine ended transcription before Stop. Audio will still be saved." else null)
            }
            override fun onEndOfSegmentedSession() {
                speechFinished(session, if (session.recording)
                    "The speech engine ended transcription before Stop. Audio will still be saved." else null)
            }
            private fun words(results: Bundle?): String =
                results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim().orEmpty()
        })

        val pipe = ParcelFileDescriptor.createPipe()
        session.readEnd = pipe[0]
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
            .putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
        try {
            recognizer.startListening(intent)
        } catch (error: Exception) {
            pipe[0].close()
            pipe[1].close()
            throw error
        }
        Thread({
            try {
                ParcelFileDescriptor.AutoCloseOutputStream(pipe[1]).use { output ->
                    while (session.readEnd === pipe[0] && session.feeding &&
                        (session.recording || session.chunks.isNotEmpty())) {
                        val bytes = session.chunks.poll(100, java.util.concurrent.TimeUnit.MILLISECONDS)
                        if (bytes != null && session.readEnd === pipe[0]) output.write(bytes)
                    }
                }
            } catch (_: Exception) {
                main.post {
                    if (session.readEnd === pipe[0]) {
                        speechFinished(session, "The device speech engine stopped accepting audio.")
                    }
                }
            }
        }, "Booklynn-voice-transcription").start()
    }

    fun setPaused(paused: Boolean, result: MethodChannel.Result) {
        val session = current
        if (session == null || !session.recording || session.stop != null) {
            result.error("INACTIVE", "There is no active recording.", null)
            return
        }
        if (session.paused == paused) {
            result.success(null)
            return
        }
        try {
            synchronized(session.micLock) {
                if (paused) {
                    session.mic.stop()
                } else {
                    session.mic.startRecording()
                    check(session.mic.recordingState == AudioRecord.RECORDSTATE_RECORDING)
                }
                session.paused = paused
            }
        } catch (_: Exception) {
            result.error("MIC", "Could not change the microphone state.", null)
            return
        }
        if (!paused && session.recognitionDone) {
            if (session.partial.isNotBlank()) session.segments.add(session.partial)
            session.partial = ""
            session.chunks.clear()
            session.recognitionDone = false
            session.feeding = true
            session.speechError = null
            try {
                startRecognition(session)
                publish(session)
            } catch (_: Exception) {
                speechFinished(session, "Transcription is unavailable. Audio will still be saved.")
            }
        }
        result.success(null)
    }

    fun stop(result: MethodChannel.Result) {
        val session = current
        if (session == null || session.stop != null) {
            result.error("INACTIVE", "There is no active recording.", null)
            return
        }
        session.stop = result
        stopMic(session)
        finishIfReady(session)
        main.postDelayed({
            if (current == session && !session.recognitionDone) {
                speechFinished(session, "Transcription did not finish. The available text and audio were saved.")
            }
        }, 5000)
    }

    fun close() {
        val session = current ?: return
        current = null
        session.discard = true
        stopMic(session)
        closeRecognition(session)
        if (session.audioSaved) session.file.delete()
        session.stop?.error("INACTIVE", "Recording was interrupted.", null)
    }

    private fun stopMic(session: Session) {
        if (!session.recording) return
        session.recording = false
        synchronized(session.micLock) {
            if (!session.paused) runCatching { session.mic.stop() }
        }
    }

    private fun speechFinished(session: Session, problem: String?) {
        if (current != session || session.recognitionDone) return
        session.recognitionDone = true
        session.speechError = problem
        closeRecognition(session)
        publish(session)
        finishIfReady(session)
    }

    private fun closeRecognition(session: Session) {
        session.feeding = false
        session.recognition?.destroy()
        session.recognition = null
        runCatching { session.readEnd?.close() }
        session.readEnd = null
    }

    private fun text(session: Session): String =
        (session.segments + listOf(session.partial)).filter { it.isNotBlank() }.joinToString("\n")

    private fun publish(session: Session) {
        if (current == session) {
            sendEvent("transcript", mapOf("text" to text(session), "notice" to session.speechError))
        }
    }

    private fun finishIfReady(session: Session) {
        val result = session.stop ?: return
        if (current != session || !session.audioSaved || !session.recognitionDone) return
        current = null
        if (session.audioBytes == 0L || session.audioError != null) {
            session.file.delete()
            result.error("RECORDING", session.audioError ?: "The recording is empty.", null)
        } else {
            result.success(mapOf("path" to session.file.absolutePath, "text" to text(session),
                "notice" to session.speechError))
        }
    }

    private fun wavHeader(size: Long): ByteArray = ByteBuffer.allocate(44)
        .order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray())
            putInt((size + 36).toInt())
            put("WAVEfmt ".toByteArray())
            putInt(16)
            putShort(1)
            putShort(1)
            putInt(RATE)
            putInt(RATE * 2)
            putShort(2)
            putShort(16)
            put("data".toByteArray())
            putInt(size.toInt())
        }.array()
}

