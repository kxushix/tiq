package com.tiq.tiq_speech

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.SpeechRecognizer
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import java.util.Locale
import kotlin.coroutines.resume
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * Speech-to-text with the Android system recogniser (no bundled model).
 *
 * Prefers fully on-device recognition (Android 12+) and falls back to the
 * default system recogniser. All calls arrive and all events leave on the
 * main thread, as SpeechRecognizer requires.
 */
class TiqSpeechPlugin :
    FlutterPlugin,
    ActivityAware,
    TiqSpeechHostApi,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var context: Context
    private var activityBinding: ActivityPluginBinding? = null
    private var eventChannel: SpeechEventsEventChannel? = null
    private val events = EventBridge()
    private var session: RecognitionSession? = null
    private var pendingPermission: CancellableContinuation<SpeechPermission>? = null

    private val activity: Activity? get() = activityBinding?.activity

    // ---- FlutterPlugin ---------------------------------------------------

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        TiqSpeechHostApi.setUp(binding.binaryMessenger, this)
        eventChannel = SpeechEventsStreamHandler.register(binding.binaryMessenger, events)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        session?.cancel()
        session = null
        TiqSpeechHostApi.setUp(binding.binaryMessenger, null)
        eventChannel?.setStreamHandler(null)
        eventChannel = null
    }

    // ---- ActivityAware (needed for the runtime permission prompt) --------

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        // The app went away: never keep the microphone open in the background.
        session?.cancel()
    }

    // ---- Host API --------------------------------------------------------

    override fun getCapabilities(localeId: String?): SpeechCapabilities {
        val available = SpeechRecognizer.isRecognitionAvailable(context)
        return SpeechCapabilities(
            available = available,
            onDeviceAvailable = available && onDeviceSupported(context),
            localeId = languageTag(localeId) ?: Locale.getDefault().toLanguageTag(),
        )
    }

    override fun checkPermission(): SpeechPermission {
        if (hasMicPermission()) return SpeechPermission.GRANTED
        if (!prefs().getBoolean(KEY_ASKED, false)) return SpeechPermission.NOT_DETERMINED
        val act = activity ?: return SpeechPermission.DENIED
        // After a "deny", Android shows the rationale flag; once the user picks
        // "don't ask again" (or denies twice) the flag is false for good.
        return if (act.shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO)) {
            SpeechPermission.DENIED
        } else {
            SpeechPermission.PERMANENTLY_DENIED
        }
    }

    override suspend fun requestPermission(): SpeechPermission {
        if (hasMicPermission()) return SpeechPermission.GRANTED
        val act = activity ?: return checkPermission()
        if (checkPermission() == SpeechPermission.PERMANENTLY_DENIED) {
            return SpeechPermission.PERMANENTLY_DENIED
        }
        return suspendCancellableCoroutine { cont ->
            pendingPermission?.resume(checkPermission())
            pendingPermission = cont
            cont.invokeOnCancellation { if (pendingPermission === cont) pendingPermission = null }
            prefs().edit().putBoolean(KEY_ASKED, true).apply()
            act.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_CODE)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val result = if (granted) SpeechPermission.GRANTED else checkPermission()
        pendingPermission?.resume(result)
        pendingPermission = null
        return true
    }

    override fun openAppSettings() {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", context.packageName, null),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        (activity ?: context).startActivity(intent)
    }

    override fun startListening(options: ListenOptions) {
        session?.cancel()
        session = null

        if (!hasMicPermission()) {
            events.fail(SpeechErrorCode.PERMISSION_DENIED, "Microphone permission is not granted.")
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            events.fail(SpeechErrorCode.NOT_AVAILABLE, "No speech recognition service on this device.")
            return
        }
        session = RecognitionSession(context, options, events::emit) { done ->
            if (session === done) session = null
        }.also { it.start() }
    }

    override fun stopListening() {
        session?.stop()
    }

    override fun cancel() {
        session?.cancel()
        session = null
    }

    // ---- Helpers ---------------------------------------------------------

    private fun hasMicPermission() =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun prefs() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    companion object {
        private const val REQUEST_CODE = 0x7149
        private const val PREFS = "tiq_speech"
        private const val KEY_ASKED = "mic_permission_asked"

        fun onDeviceSupported(context: Context): Boolean =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                SpeechRecognizer.isOnDeviceRecognitionAvailable(context)

        /** "en_IN" → "en-IN"; blank → null. */
        fun languageTag(localeId: String?): String? =
            localeId?.trim()?.takeIf { it.isNotEmpty() }?.replace('_', '-')
    }
}

/** Holds the Dart-side event sink and always emits on the main thread. */
internal class EventBridge : SpeechEventsStreamHandler() {
    private var sink: PigeonEventSink<SpeechEvent>? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onListen(p0: Any?, sink: PigeonEventSink<SpeechEvent>) {
        this.sink = sink
    }

    override fun onCancel(p0: Any?) {
        sink = null
    }

    fun emit(event: SpeechEvent) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            sink?.success(event)
        } else {
            main.post { sink?.success(event) }
        }
    }

    fun fail(code: SpeechErrorCode, message: String) {
        emit(SpeechFailure(code, message))
        emit(SpeechEnded())
    }
}
