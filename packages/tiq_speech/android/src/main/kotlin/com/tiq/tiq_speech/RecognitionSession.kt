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
 * One tap-to-talk session on top of [SpeechRecognizer] that survives pauses.
 *
 * Android's recogniser ends after a short silence. When that happens and the
 * session was not stopped, the text is sent as a [SpeechSegment] and the
 * recogniser starts again, so the user can pause to think. The Dart side
 * decides when the user is really done and calls [stop].
 *
 * Emits, in order: SpeechStarted, SpeechLevel/SpeechPartial/SpeechSegment
 * (many), then exactly one of SpeechFinal or SpeechFailure, then SpeechEnded.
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
    private var hadSegments = false
    private var restartsWithoutText = 0
    private var lastLevelAt = 0L

    fun start() {
        begin(options.preferOnDevice)
        val max = options.maxDurationMs ?: DEFAULT_MAX_DURATION_MS
        main.postDelayed({ stop() }, max)
    }

    /** Ends recording; the final result follows. */
    fun stop() {
        if (finished || stopRequested) return
        stopRequested = true
        recognizer?.stopListening()
        // Some OEM recognisers never answer a stop. Do not hang the UI.
        // Between segments there may be nothing pending, so wait less.
        val wait = if (lastPartial.isEmpty() && hadSegments) SHORT_STOP_TIMEOUT_MS else STOP_TIMEOUT_MS
        main.postDelayed({ if (!finished) finishAfterStop() }, wait)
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
        // A hint only; many recognisers ignore it. Pauses are handled by
        // restarting (see onResults/onError), not by this value.
        putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2000L)
        putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 1500L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Punctuation and capitalisation, where the recogniser supports it.
            putExtra(
                RecognizerIntent.EXTRA_ENABLE_FORMATTING,
                RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY,
            )
            options.contextualPhrases?.takeIf { it.isNotEmpty() }?.let {
                putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, ArrayList(it))
            }
        }
    }

    /** Starts the next segment on the same recogniser. */
    private fun restart() {
        if (finished || stopRequested) return
        if (++restartsWithoutText > MAX_RESTARTS_WITHOUT_TEXT) {
            finishAfterStop()
            return
        }
        main.postDelayed({
            if (!finished && !stopRequested) recognizer?.startListening(buildIntent())
        }, RESTART_DELAY_MS)
    }

    /** Sends the current segment's text on and starts the next segment. */
    private fun commitSegment(text: String) {
        if (text.isNotBlank()) {
            emit(SpeechSegment(text))
            hadSegments = true
        }
        lastPartial = ""
        restart()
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
        restartsWithoutText = 0
        emit(SpeechPartial(text))
    }

    override fun onResults(results: Bundle?) {
        if (finished) return
        val text = results.firstText()?.takeIf { it.isNotBlank() } ?: lastPartial
        if (!stopRequested) {
            // The recogniser ended on a pause, not because the user is done.
            commitSegment(text)
            return
        }
        val confidence = results
            ?.getFloatArray(SpeechRecognizer.CONFIDENCE_SCORES)
            ?.firstOrNull()
            ?.takeIf { it >= 0f }
            ?.toDouble()
        lastPartial = text
        finishAfterStop(confidence)
    }

    override fun onError(error: Int) {
        if (finished) return

        if (stopRequested) {
            finishAfterStop()
            return
        }

        // On-device pack missing for this language: retry once with the
        // default system recogniser before reporting anything.
        if (onDevice && !fellBack && !hadSegments && lastPartial.isEmpty() && error in FALLBACK_ERRORS) {
            fellBack = true
            destroyRecognizer()
            begin(preferOnDevice = false)
            return
        }

        when (error) {
            // Silence ended the segment: keep what was said and listen on.
            SpeechRecognizer.ERROR_NO_MATCH,
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> commitSegment(lastPartial)

            // Some recognisers need a fresh instance to start again.
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY,
            SpeechRecognizer.ERROR_CLIENT -> if (hadSegments || lastPartial.isNotBlank()) {
                if (lastPartial.isNotBlank()) {
                    emit(SpeechSegment(lastPartial))
                    hadSegments = true
                    lastPartial = ""
                }
                destroyRecognizer()
                begin(onDevice)
            } else {
                fail(error)
            }

            else -> if (hadSegments || lastPartial.isNotBlank()) {
                // Do not throw away words already heard.
                finishAfterStop()
            } else {
                fail(error)
            }
        }
    }

    override fun onBeginningOfSpeech() {}
    override fun onEndOfSpeech() {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEvent(eventType: Int, params: Bundle?) {}

    // ---- Helpers -----------------------------------------------------------

    /** Final = the last (possibly empty) segment; earlier ones were sent. */
    private fun finishAfterStop(confidence: Double? = null) {
        if (finished) return
        if (lastPartial.isNotBlank() || hadSegments) {
            emit(SpeechFinal(lastPartial, confidence))
        } else {
            emit(SpeechFailure(SpeechErrorCode.NO_MATCH, "No speech was recognised."))
        }
        recognizer?.cancel()
        finish()
    }

    private fun fail(error: Int) {
        emit(SpeechFailure(mapError(error), "Android SpeechRecognizer error $error"))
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
        const val DEFAULT_MAX_DURATION_MS = 60_000L
        const val STOP_TIMEOUT_MS = 3000L
        const val SHORT_STOP_TIMEOUT_MS = 700L
        const val RESTART_DELAY_MS = 60L
        const val LEVEL_INTERVAL_MS = 50L

        /** Guards against a recogniser that fails in a loop. */
        const val MAX_RESTARTS_WITHOUT_TEXT = 12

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
    }
}
