package app.toneconquest

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import com.rmsl.juce.Java
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and answers the engine channel.
 *
 * The Dart side sends one method name per tc_api.h function and gets the value
 * back. If the native library cannot be loaded, the channel reports an error
 * and the UI shows that the engine is not reachable.
 *
 * Start asks for the record permission first. Android needs it to open an
 * input, and the guitar comes in on the device input. Without the permission
 * the engine still starts: it opens the output alone and plays the built-in
 * test tone.
 */
class MainActivity : FlutterActivity() {
    private var pendingStart: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // JUCE needs the app Context before its first use, and the audio device
        // code is its first use. Without this call the device list is read
        // through null Java class handles, and the app crashes on Start.
        Java.initialiseJUCE(this)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "version" -> result.success(EngineNative.nativeVersion())
                        "apiVersion" -> result.success(EngineNative.nativeApiVersion())
                        "juceVersion" -> result.success(EngineNative.nativeJuceVersion())
                        "start" -> startWithPermission(result)
                        "stop" -> result.success(EngineNative.nativeStop() == 0)
                        "isRunning" -> result.success(EngineNative.nativeIsRunning() == 1)
                        "audioDeviceName" -> result.success(EngineNative.nativeAudioDeviceName())
                        "audioSampleRate" -> result.success(EngineNative.nativeAudioSampleRate())
                        "inputChannels" -> result.success(EngineNative.nativeInputChannels())
                        "inputChannel" -> result.success(EngineNative.nativeInputChannel())
                        "setInputChannel" -> {
                            val channel = call.argument<Int>("channel") ?: -1
                            result.success(EngineNative.nativeSetInputChannel(channel) == 0)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Throwable) {
                    result.error("engine_unavailable", error.message, null)
                }
            }
    }

    private fun startWithPermission(result: MethodChannel.Result) {
        val granted = checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

        if (granted) {
            result.success(EngineNative.nativeStart() == 0)
            return
        }

        // The answer waits for the permission dialog. Starting either way is
        // correct: without the permission the chain uses the test tone.
        pendingStart = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_RECORD_AUDIO)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode != REQUEST_RECORD_AUDIO) {
            return
        }

        val result = pendingStart ?: return
        pendingStart = null

        // Without the permission the input must not be opened at all, so the
        // engine starts with the output alone and plays its test tone.
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val started = if (granted) EngineNative.nativeStart() else EngineNative.nativeStartOutputOnly()

        result.success(started == 0)
    }

    private companion object {
        const val CHANNEL = "app.toneconquest/engine"
        const val REQUEST_RECORD_AUDIO = 4001
    }
}
