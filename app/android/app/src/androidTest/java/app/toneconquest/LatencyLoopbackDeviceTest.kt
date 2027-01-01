package app.toneconquest

import android.os.Build
import android.os.SystemClock
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rmsl.juce.Java
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Measures real round-trip latency on a phone with a loopback cable from an
 * output of the interface to one of its inputs. Results are written to
 * files/loopback_latency.csv in the app's files folder and compared with the
 * release latency targets. Use tools/loopback_check.sh to run it and pull the
 * CSV.
 */
@RunWith(AndroidJUnit4::class)
class LatencyLoopbackDeviceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    @Test
    fun measureRoundTripLatencyAt128And256Frames() {
        val context = instrumentation.targetContext
        val resultFile = File(context.filesDir, "loopback_latency.csv")
        val device = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
        val android = Build.VERSION.RELEASE
        val timestamp = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssZ", Locale.US).format(Date())

        onMain {
            Java.initialiseJUCE(context)
            EngineNative.nativeStop()
        }

        try {
            for (requested in intArrayOf(128, 256)) {
                var setStatus = -1
                onMain {
                    EngineNative.nativeStop()
                    setStatus = EngineNative.nativeSetAudioBufferFrames(requested)
                }
                assertEquals("Request $requested frames", 0, setStatus)

                var startStatus = -1
                onMain {
                    startStatus = EngineNative.nativeStart()
                }
                if (startStatus != 0) {
                    assumeTrue(
                        "The device has no loopback-capable audio input: start failed with $startStatus",
                        false,
                    )
                }
                if (EngineNative.nativeInputChannels() <= 0) {
                    assumeTrue(
                        "The device has no loopback-capable audio input",
                        false,
                    )
                }

                Thread.sleep(250)
                val actualFrames = EngineNative.nativeAudioBufferSize()
                val sampleRate = EngineNative.nativeAudioSampleRate()
                val interfaceName = EngineNative.nativeAudioDeviceName()
                val isUsb = interfaceName.contains("usb", ignoreCase = true)
                val targetMs = when {
                    isUsb && requested <= 128 -> 15.0
                    isUsb -> 25.0
                    else -> 30.0
                }

                val measurements = ArrayList<Double>()
                for (run in 0 until RUNS) {
                    var armStatus = -1
                    onMain {
                        armStatus = EngineNative.nativeStartLoopback()
                    }
                    assertEquals("Arm loopback probe at $requested frames", 0, armStatus)

                    val deadline = SystemClock.uptimeMillis() + CAPTURE_TIMEOUT_MS
                    var status = EngineNative.nativeLoopbackStatus()
                    while ((status == 1 || status == 2) && SystemClock.uptimeMillis() < deadline) {
                        Thread.sleep(20)
                        status = EngineNative.nativeLoopbackStatus()
                    }
                    assertTrue(
                        "Loopback capture timed out at $requested frames (status $status)",
                        status == 3 || status == 4,
                    )

                    var result = DoubleArray(4)
                    onMain {
                        result = EngineNative.nativeLoopbackResult()
                    }
                    if (result[0].toInt() == 2) {
                        assumeTrue(
                            "No loopback signal at $requested frames. Connect an output to an " +
                                "input on the interface and check the input gain.",
                            false,
                        )
                    }
                    assertEquals(
                        "Loopback measurement at $requested frames",
                        0,
                        result[0].toInt(),
                    )
                    measurements.add(result[1])
                    Thread.sleep(100)
                }

                measurements.sort()
                val medianMs = measurements[measurements.size / 2]
                val pass = medianMs <= targetMs

                val header = "device,android,interface,input_source,requested_frames," +
                    "actual_frames,sample_rate_hz,latency_ms,target_ms,pass,timestamp"
                if (!resultFile.exists()) {
                    resultFile.writeText("$header\n", Charsets.UTF_8)
                }
                val row = listOf(
                    csv(device),
                    csv(android),
                    csv(interfaceName),
                    csv(if (isUsb) "USB interface" else "device input"),
                    requested.toString(),
                    actualFrames.toString(),
                    sampleRate.toString(),
                    String.format(Locale.US, "%.2f", medianMs),
                    String.format(Locale.US, "%.2f", targetMs),
                    pass.toString(),
                    csv(timestamp),
                ).joinToString(",")
                resultFile.appendText("$row\n", Charsets.UTF_8)

                assertTrue(
                    "Median latency ${String.format(Locale.US, "%.2f", medianMs)} ms at " +
                        "$requested frames (actual $actualFrames frames) exceeds the " +
                        "$targetMs ms target on $interfaceName",
                    pass,
                )
            }
        } finally {
            onMain {
                EngineNative.nativeStop()
            }
        }
    }

    private fun onMain(block: () -> Unit) {
        instrumentation.runOnMainSync(block)
    }

    private fun csv(value: String): String {
        return "\"" + value.replace("\"", "\"\"") + "\""
    }

    private companion object {
        const val RUNS = 5
        const val CAPTURE_TIMEOUT_MS = 3000L
    }
}
