package app.toneconquest.tone_conquest

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and answers the engine channel.
 *
 * The Dart side sends one method name per tc_api.h function and gets the value
 * back. If the native library cannot be loaded, the channel reports an error
 * and the UI shows that the engine is not reachable.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "version" -> result.success(EngineNative.nativeVersion())
                        "apiVersion" -> result.success(EngineNative.nativeApiVersion())
                        "juceVersion" -> result.success(EngineNative.nativeJuceVersion())
                        "start" -> result.success(EngineNative.nativeStart() == 0)
                        "stop" -> result.success(EngineNative.nativeStop() == 0)
                        "isRunning" -> result.success(EngineNative.nativeIsRunning() == 1)
                        "audioDeviceName" -> result.success(EngineNative.nativeAudioDeviceName())
                        "audioSampleRate" -> result.success(EngineNative.nativeAudioSampleRate())
                        else -> result.notImplemented()
                    }
                } catch (error: Throwable) {
                    result.error("engine_unavailable", error.message, null)
                }
            }
    }

    private companion object {
        const val CHANNEL = "app.toneconquest/engine"
    }
}
