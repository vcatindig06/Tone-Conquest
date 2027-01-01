package app.toneconquest

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rmsl.juce.Java
import kotlin.math.max
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class StereoPanDeviceTest {
    @Test
    fun stereoChorusPanMovesAcrossBothDeviceOutputChannels() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        var startStatus = -1
        instrumentation.runOnMainSync {
            Java.initialiseJUCE(instrumentation.targetContext)
            startStatus = EngineNative.nativeStartOutputOnly()
        }
        assertEquals("The emulator audio output must start", 0, startStatus)

        try {
            val slots = IntArray(16) { -1 }
            slots[0] = STEREO_CHORUS_NATIVE_BLOCK

            var routingStatus = -1
            instrumentation.runOnMainSync {
                routingStatus = EngineNative.nativeSetGridRouting(
                    slots,
                    intArrayOf(0, 1),
                    2,
                    8,
                )
                assertEquals(
                    "Configure the stereo chorus lane split",
                    0,
                    EngineNative.nativeSetGridSplitter(
                        intArrayOf(4),
                        intArrayOf(8),
                        intArrayOf(0),
                        intArrayOf(0),
                        intArrayOf(0),
                        intArrayOf(0),
                        floatArrayOf(50f),
                        floatArrayOf(50f),
                        floatArrayOf(50f),
                        floatArrayOf(50f),
                        1,
                    ),
                )
                assertEquals(
                    "Enable the stereo chorus",
                    0,
                    EngineNative.nativeSetBypass(STEREO_CHORUS_NATIVE_BLOCK, false),
                )

                // Full-wet, wide chorus, matching the native DSP stereo test.
                val parameters = arrayOf(
                    328 to 50f,  // Rate
                    329 to 100f, // Depth
                    330 to 50f,  // Delay
                    331 to 0f,   // Feedback
                    332 to 50f,  // Width
                    333 to 100f, // Tone
                    334 to 100f, // Mix
                    335 to 0f,   // Sync
                )
                for ((id, value) in parameters) {
                    assertEquals(
                        "Set chorus parameter $id",
                        0,
                        EngineNative.nativeSetParameter(id, value),
                    )
                }
            }
            assertEquals("Configure the stereo chorus grid row", 0, routingStatus)

            waitForStereoDevice()

            val hardLeft = measurePan(0f)
            assertTrue("Full-left pan must retain left output: ${hardLeft[0]}", hardLeft[0] > 0.005f)
            assertTrue(
                "Full-left pan must silence right output; L=${hardLeft[0]} R=${hardLeft[1]}",
                hardLeft[1] <= max(hardLeft[0] * 0.001f, 0.0001f),
            )

            val center = measurePan(50f)
            assertTrue("Center pan must retain left output: ${center[0]}", center[0] > 0.005f)
            assertTrue("Center pan must retain right output: ${center[1]}", center[1] > 0.005f)
            assertTrue(
                "Centered chorus must retain distinct L/R content; L=${center[0]} R=${center[1]} difference=${center[2]}",
                center[2] > (center[0] + center[1]) * 0.05f,
            )

            val hardRight = measurePan(100f)
            assertTrue("Full-right pan must retain right output: ${hardRight[1]}", hardRight[1] > 0.005f)
            assertTrue(
                "Full-right pan must silence left output; L=${hardRight[0]} R=${hardRight[1]}",
                hardRight[0] <= max(hardRight[1] * 0.001f, 0.0001f),
            )
        } finally {
            instrumentation.runOnMainSync {
                EngineNative.nativeStop()
            }
        }
    }

    private fun applyPan(pan: Float) {
        var status = -1
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            status = EngineNative.nativeSetGridMixer(
                floatArrayOf(50f, 0f),
                floatArrayOf(pan, 50f),
                intArrayOf(0),
                intArrayOf(0),
                intArrayOf(0),
                floatArrayOf(50f),
                1,
            )
        }
        assertEquals("Set mixer pan to $pan", 0, status)
    }

    private fun waitForStereoDevice() {
        repeat(40) {
            if (EngineNative.nativeOutputChannelCount() >= 2) return
            Thread.sleep(50)
        }
        assertTrue(
            "Expected a two-channel device; observed ${EngineNative.nativeOutputChannelCount()}",
            EngineNative.nativeOutputChannelCount() >= 2,
        )
    }

    private fun measurePan(pan: Float): FloatArray {
        applyPan(pan)
        Thread.sleep(300)

        val maximums = FloatArray(3)
        repeat(12) {
            Thread.sleep(25)
            val sample = EngineNative.nativeReadOutputMetrics()
            for (index in maximums.indices) {
                maximums[index] = max(maximums[index], sample[index])
            }
        }
        return maximums
    }

    private companion object {
        // tc::ToneChain::Block::stereoChorus in chain.h.
        const val STEREO_CHORUS_NATIVE_BLOCK = 42
    }
}
