// Repeatable round-trip latency check for a real audio interface.
//
// Wire one output of the interface back to one input, then run this tool with
// the interface connected. It measures at 128 and 256 frame buffer requests,
// repeats each measurement, and prints one CSV row per request.
//
// On Android phones use the LatencyLoopbackDeviceTest instrumentation test via
// tools/loopback_check.sh instead.

#include "tc_api.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

namespace
{
    constexpr int defaultRuns = 5;
    constexpr int warmupMs = 250;
    constexpr int captureTimeoutMs = 3000;

    double median (std::vector<double> values)
    {
        if (values.empty())
            return 0.0;
        std::sort (values.begin(), values.end());
        const size_t middle = values.size() / 2;
        if (values.size() % 2 == 1)
            return values[middle];
        return 0.5 * (values[middle - 1] + values[middle]);
    }

    bool waitForProbe()
    {
        const auto deadline = std::chrono::steady_clock::now()
            + std::chrono::milliseconds (captureTimeoutMs);
        while (std::chrono::steady_clock::now() < deadline)
        {
            const int status = tc_engine_loopback_status();
            if (status == 3 || status == 4)
                return true;
            std::this_thread::sleep_for (std::chrono::milliseconds (20));
        }
        return false;
    }

    double targetMs (const std::string& deviceName, int frames)
    {
        const bool usb = deviceName.find ("USB") != std::string::npos
            || deviceName.find ("usb") != std::string::npos;
        if (usb)
            return frames <= 128 ? 15.0 : 25.0;
        return 30.0;
    }

    std::string csvEscape (const std::string& text)
    {
        std::string out = "\"";
        for (const char c : text)
        {
            if (c == '"')
                out += "\"\"";
            else
                out += c;
        }
        out += "\"";
        return out;
    }
}

int main (int argc, char** argv)
{
    int runs = defaultRuns;
    std::string label = "host";
    std::string interfaceName;
    for (int i = 1; i < argc; ++i)
    {
        if (std::strcmp (argv[i], "--runs") == 0 && i + 1 < argc)
            runs = std::max (1, std::atoi (argv[++i]));
        else if (std::strcmp (argv[i], "--device") == 0 && i + 1 < argc)
            label = argv[++i];
    }

    std::printf ("device,android,interface,input_source,requested_frames,actual_frames,"
                 "sample_rate_hz,latency_ms,target_ms,pass,timestamp\n");

    for (const int requested : { 128, 256 })
    {
        tc_engine_stop();
        if (tc_engine_set_audio_buffer_frames (requested) != 0)
        {
            std::fprintf (stderr, "FAIL: could not request %d frames\n", requested);
            return 1;
        }

        if (tc_engine_start() != 0)
        {
            std::fprintf (stderr, "FAIL: could not start the audio engine with input\n");
            return 1;
        }

        interfaceName = tc_engine_audio_device_name();
        const int actualFrames = tc_engine_audio_buffer_size();
        const int sampleRate = tc_engine_audio_sample_rate();
        const bool hasInput = tc_engine_input_channels() > 0;
        std::this_thread::sleep_for (std::chrono::milliseconds (warmupMs));

        std::vector<double> measurements;
        bool noSignal = ! hasInput;
        for (int run = 0; run < runs && ! noSignal; ++run)
        {
            if (tc_engine_loopback_start() != 0)
            {
                std::fprintf (stderr, "FAIL: could not arm loopback probe at %d frames\n", requested);
                tc_engine_stop();
                return 1;
            }

            if (! waitForProbe())
            {
                std::fprintf (stderr, "FAIL: loopback capture timed out at %d frames\n", requested);
                tc_engine_stop();
                return 2;
            }

            double latencyMs = 0.0;
            int lagSamples = 0;
            const int status = tc_engine_loopback_result (&latencyMs, &lagSamples);
            if (status == 2)
            {
                noSignal = true;
                break;
            }
            if (status != 0)
            {
                std::fprintf (stderr, "FAIL: loopback result unavailable at %d frames\n", requested);
                tc_engine_stop();
                return 1;
            }
            measurements.push_back (latencyMs);
            std::this_thread::sleep_for (std::chrono::milliseconds (100));
        }

        if (noSignal)
        {
            std::fprintf (stderr,
                "FAIL: no loopback signal at %d frames. Wire an output to an input "
                "and check the input gain.\n", requested);
            tc_engine_stop();
            return 2;
        }

        const double measured = median (measurements);
        const double target = targetMs (interfaceName, requested);
        const bool pass = measured <= target;
        std::printf ("%s,%s,%s,%s,%d,%d,%d,%.2f,%.2f,%s,%ld\n",
                     csvEscape (label).c_str(),
                     csvEscape ("host").c_str(),
                     csvEscape (interfaceName).c_str(),
                     csvEscape (hasInput ? "interface input" : "none").c_str(),
                     requested, actualFrames, sampleRate, measured, target,
                     pass ? "true" : "false",
                     (long) std::chrono::duration_cast<std::chrono::seconds> (
                         std::chrono::system_clock::now().time_since_epoch()).count());
        tc_engine_stop();
    }

    return 0;
}
