package com.tiq.tiq_speech

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer

/**
 * One tap-to-talk session on top of [SpeechRecognizer].
 *
 * Emits, in order: SpeechStarted, SpeechLevel/SpeechPartial (many),
 * then exactly one of SpeechFinal or SpeechFailure, then SpeechEnded.
 */
internal class RecognitionSession(
    private val context: Context,
    private val options: ListenOptions,
    private val emit: (SpeechEvent) -> Unit,
    private val onFinished: (RecognitionSession) -> Unit,
) : RecognitionListener {

    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var onDevice = false
    private var fellBack = false
    private var started = false
    private var stopRequested = false
    private var finished = false
    private var lastPartial = ""
    private var lastLevelAt = 0L

    fun start() = begin(options.preferOnDevice)

    /** Ends recording; the final result follows. */
    fun stop() {
        if (finished || stopRequested) return
        stopRequested = true
        recognizer?.stopListening()
        // Some OEM recognisers never answer a stop. Do not hang the UI.
        main.postDelayed({ if (!finished) finishWithLastPartialOr(SpeechErrorCode.NO_MATCH) }, STOP_TIMEOUT_MS)
    }

    /** Ends recording and drops the result. */
    fun cancel() {
        if (finished) return
        recognizer?.cancel()
        finish()
    }

    private fun begin(preferOnDevice: Boolean) {
        onDevice = preferOnDevice && TiqSpeechPlugin.onDeviceSupported(context)
        val r = if (onDevice && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } else {
            SpeechRecognizer.createSpeechRecognizer(context)
        }
        recognizer = r
        r.setRecognitionListener(this)
        r.startListening(buildIntent())
    }

    private fun buildIntent() = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, context.packageName)
        putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, options.partialResults)
        putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, options.preferOnDevice)
        TiqSpeechPlugin.languageTag(options.localeId)?.let {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, it)
        }
        // Let people pause to think before the recogniser decides they are done.
        putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2000L)
        putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 1500L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Punctuation and capitalisation, where the recogniser supports it.
            putExtra(
                RecognizerIntent.EXTRA_ENABLE_FORMATTING,
                RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY,
            )
        }
    }

    // ---- RecognitionListener ----------------------------------------------

    override fun onReadyForSpeech(params: Bundle?) {
        if (started) return
        started = true
        emit(SpeechStarted(onDevice))
    }

    override fun onRmsChanged(rmsdB: Float) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastLevelAt < LEVEL_INTERVAL_MS) return
        lastLevelAt = now
        // Typical range is about -2 dB (silence) to 10 dB (loud speech).
        emit(SpeechLevel(((rmsdB + 2.0) / 12.0).coerceIn(0.0, 1.0)))
    }

    override fun onPartialResults(partialResults: Bundle?) {
        val text = partialResults.firstText() ?: return
        if (text.isBlank() || text == lastPartial) return
        lastPartial = text
        emit(SpeechPartial(text))
    }

    override fun onResults(results: Bundle?) {
        if (finished) return
        val text = results.firstText()
        if (text.isNullOrBlank()) {
            finishWithLastPartialOr(SpeechErrorCode.NO_MATCH)
            return
        }
        val confidence = results
            ?.getFloatArray(SpeechRecognizer.CONFIDENCE_SCORES)
            ?.firstOrNull()
            ?.takeIf { it >= 0f }
            ?.toDouble()
        emit(SpeechFinal(text, confidence))
        finish()
    }

    override fun onError(error: Int) {
        if (finished) return

        // On-device pack missing for this language: retry once with the
        // default system recogniser before reporting anything.
        if (onDevice && !fellBack && lastPartial.isEmpty() && error in FALLBACK_ERRORS) {
            fellBack = true
            destroyRecognizer()
            begin(preferOnDevice = false)
            return
        }

        // After a stop (or a timeout), many recognisers report NO_MATCH or
        // CLIENT even though they already streamed the words. Keep them.
        if (lastPartial.isNotBlank() && (stopRequested || error in SOFT_ERRORS)) {
            emit(SpeechFinal(lastPartial, null))
            finish()
            return
        }
        emit(SpeechFailure(mapError(error), "Android SpeechRecognizer error $error"))
        finish()
    }

    override fun onBeginningOfSpeech() {}
    override fun onEndOfSpeech() {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEvent(eventType: Int, params: Bundle?) {}

    // ---- Helpers -----------------------------------------------------------

    private fun finishWithLastPartialOr(code: SpeechErrorCode) {
        if (finished) return
        if (lastPartial.isNotBlank()) {
            emit(SpeechFinal(lastPartial, null))
        } else {
            emit(SpeechFailure(code, "No speech was recognised."))
        }
        recognizer?.cancel()
        finish()
    }

    private fun finish() {
        if (finished) return
        finished = true
        main.removeCallbacksAndMessages(null)
        // Destroying inside a listener callback crashes some recognisers.
        main.post { destroyRecognizer() }
        emit(SpeechEnded())
        onFinished(this)
    }

    private fun destroyRecognizer() {
        recognizer?.setRecognitionListener(null)
        recognizer?.destroy()
        recognizer = null
    }

    private fun Bundle?.firstText(): String? =
        this?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()

    private fun mapError(error: Int): SpeechErrorCode = when (error) {
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
        SpeechRecognizer.ERROR_NETWORK,
        SpeechRecognizer.ERROR_SERVER,
        ERROR_SERVER_DISCONNECTED -> SpeechErrorCode.NETWORK
        SpeechRecognizer.ERROR_AUDIO -> SpeechErrorCode.AUDIO
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> SpeechErrorCode.SPEECH_TIMEOUT
        SpeechRecognizer.ERROR_NO_MATCH -> SpeechErrorCode.NO_MATCH
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY,
        ERROR_TOO_MANY_REQUESTS -> SpeechErrorCode.BUSY
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> SpeechErrorCode.PERMISSION_DENIED
        ERROR_LANGUAGE_NOT_SUPPORTED,
        ERROR_LANGUAGE_UNAVAILABLE -> SpeechErrorCode.LANGUAGE_NOT_SUPPORTED
        else -> SpeechErrorCode.UNKNOWN
    }

    private companion object {
        const val STOP_TIMEOUT_MS = 3000L
        const val LEVEL_INTERVAL_MS = 50L

        // Constants added after minSdk 24; the values are stable.
        const val ERROR_TOO_MANY_REQUESTS = 10
        const val ERROR_SERVER_DISCONNECTED = 11
        const val ERROR_LANGUAGE_NOT_SUPPORTED = 12
        const val ERROR_LANGUAGE_UNAVAILABLE = 13
        const val ERROR_CANNOT_CHECK_SUPPORT = 14

        val FALLBACK_ERRORS = setOf(
            ERROR_LANGUAGE_NOT_SUPPORTED,
            ERROR_LANGUAGE_UNAVAILABLE,
            ERROR_CANNOT_CHECK_SUPPORT,
            SpeechRecognizer.ERROR_CLIENT,
            SpeechRecognizer.ERROR_SERVER,
        )
        val SOFT_ERRORS = setOf(
            SpeechRecognizer.ERROR_NO_MATCH,
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT,
            SpeechRecognizer.ERROR_CLIENT,
        )
    }
}
