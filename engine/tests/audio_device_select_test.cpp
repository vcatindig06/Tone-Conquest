// Host test for USB audio device selection rules. No audio device needed.
//
// The test feeds fixed device lists to the selector and checks the chosen
// input and output ids. It covers auto-picking a USB interface, keeping a
// manual choice, output matching by name, and fallback when a device is gone.

#include "audio/buffer_mode.h"
#include "audio/device_select.h"
#include "dsp/input_select.h"

#include <cstdio>
#include <string>
#include <vector>

namespace
{
    int failures = 0;

    void check (bool condition, const char* message)
    {
        if (! condition)
        {
            std::printf ("FAIL: %s\n", message);
            ++failures;
        }
    }

    tc::AudioDevice device (int id, const char* name, bool isInput, bool isUsb, bool isDefault = false)
    {
        tc::AudioDevice out;
        out.id = id;
        out.name = name;
        out.isInput = isInput;
        out.isUsb = isUsb;
        out.isDefault = isDefault;
        return out;
    }
}

int main()
{
    //==========================================================================
    /* USB type detection: the Android AudioDeviceInfo USB types are accepted
     * and other types are rejected. */
    check (tc::isUsbAudioDeviceType (11), "USB device type must be USB");
    check (tc::isUsbAudioDeviceType (12), "USB accessory type must be USB");
    check (tc::isUsbAudioDeviceType (22), "USB headset type must be USB");
    check (! tc::isUsbAudioDeviceType (2), "built-in speaker is not USB");
    check (! tc::isUsbAudioDeviceType (15), "built-in microphone is not USB");

    check (tc::isUsbAudioDeviceName ("Scarlett 2i2 USB device"), "USB device name is USB");
    check (tc::isUsbAudioDeviceName ("Focusrite USB HEADSET"), "USB name check ignores case");
    check (! tc::isUsbAudioDeviceName ("Built-in Speaker"), "plain name is not USB");

    //==========================================================================
    /* Ids from names are stable, positive, and different per direction. */
    {
        const int inputId = tc::audioDeviceIdFromName ("System Default (Input)", true);
        const int outputId = tc::audioDeviceIdFromName ("System Default (Output)", false);
        check (inputId > 0, "input id must be positive");
        check (outputId > 0, "output id must be positive");
        check (inputId == tc::audioDeviceIdFromName ("System Default (Input)", true),
               "input id must be stable");
        check (inputId != outputId, "same name on input and output gets different ids");
    }

    //==========================================================================
    /* Auto selection prefers a USB interface over the built-in devices. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (40, "Scarlett 2i2 USB device", false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, -1, -1, true);
        check (choice.inputId == 30, "auto input picks the USB interface");
        check (choice.outputId == 40, "auto output picks the USB interface");
        check (choice.usedUsbInput, "USB input flag is set");
        check (choice.usedUsbOutput, "USB output flag is set");
    }

    //==========================================================================
    /* No USB device: fall back to the marked system default. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, false),
            device (11, "Line Analog", true, false, true),
            device (20, "Built-in Speaker", false, false, false),
            device (21, "Wired Headphones", false, false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, -1, -1, true);
        check (choice.inputId == 11, "no USB input falls back to the default input");
        check (choice.outputId == 21, "no USB output falls back to the default output");
        check (! choice.usedUsbInput && ! choice.usedUsbOutput, "no USB flag without USB");
    }

    //==========================================================================
    /* A manual choice is kept even when a USB interface appears later. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (40, "Scarlett 2i2 USB device", false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, 10, 20, true);
        check (choice.inputId == 10, "pinned input is kept over USB");
        check (choice.outputId == 20, "pinned output is kept over USB");
        check (! choice.usedUsbInput && ! choice.usedUsbOutput, "pinned non-USB is not marked USB");
    }

    //==========================================================================
    /* A pinned USB output stays selected while the USB input is automatic. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (40, "Scarlett 2i2 USB device", false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, -1, 40, true);
        check (choice.inputId == 30, "auto input still picks USB");
        check (choice.outputId == 40, "pinned USB output stays selected");
    }

    //==========================================================================
    /* A removed pinned device falls back to automatic USB selection. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (40, "Scarlett 2i2 USB device", false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, 999, 888, true);
        check (choice.inputId == 30, "missing pinned input falls back to USB");
        check (choice.outputId == 40, "missing pinned output falls back to USB");
    }

    //==========================================================================
    /* USB interface with one direction missing: the output matches the USB
     * input by product name even when the output entry is not marked USB. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (35, "Scarlett 2i2 USB device", false, false),
        };

        const auto choice = tc::chooseAudioDevices (devices, -1, -1, true);
        check (choice.inputId == 30, "USB input is chosen");
        check (choice.outputId == 35, "output with the same USB name is chosen");
    }

    //==========================================================================
    /* preferUsb = false keeps the system default even when USB is present. */
    {
        const std::vector<tc::AudioDevice> devices = {
            device (10, "Built-in Microphone", true, false, true),
            device (20, "Built-in Speaker", false, false, true),
            device (30, "Scarlett 2i2 USB device", true, true),
            device (40, "Scarlett 2i2 USB device", false, true),
        };

        const auto choice = tc::chooseAudioDevices (devices, -1, -1, false);
        check (choice.inputId == 10, "disabled USB preference keeps default input");
        check (choice.outputId == 20, "disabled USB preference keeps default output");
    }

    //==========================================================================
    /* Empty list gives no choice. */
    {
        const auto choice = tc::chooseAudioDevices ({}, -1, -1, true);
        check (choice.inputId == -1, "empty list has no input");
        check (choice.outputId == -1, "empty list has no output");
    }

    //==========================================================================
    /* A list with only an input or only an output still selects what exists. */
    {
        const std::vector<tc::AudioDevice> inputOnly = {
            device (30, "Scarlett 2i2 USB device", true, true),
        };
        const auto choice = tc::chooseAudioDevices (inputOnly, -1, -1, true);
        check (choice.inputId == 30, "input-only list picks the input");
        check (choice.outputId == -1, "input-only list has no output");
    }

    //==========================================================================
    /* Audio buffer mode picks a whole device burst, with the largest buffer
     * for the glitch fix. */
    {
        const std::vector<int> sizes = { 96, 192, 288, 384, 480, 768, 1536 };
        check (tc::isValidAudioBufferMode (0), "low latency mode is valid");
        check (tc::isValidAudioBufferMode (3), "glitch fix mode is valid");
        check (! tc::isValidAudioBufferMode (-1), "negative buffer mode is invalid");
        check (! tc::isValidAudioBufferMode (4), "unknown buffer mode is invalid");
        check (tc::chooseBufferSizeForMode (sizes, tc::audioBufferModeLowLatency) == 96,
               "low latency uses one burst");
        check (tc::chooseBufferSizeForMode (sizes, tc::audioBufferModeBalanced) == 192,
               "balanced uses two bursts");
        check (tc::chooseBufferSizeForMode (sizes, tc::audioBufferModeSafe) == 384,
               "safe uses four bursts");
        check (tc::chooseBufferSizeForMode (sizes, tc::audioBufferModeGlitchFix) == 1536,
               "glitch fix uses the largest buffer");
        check (tc::chooseBufferSizeForMode ({}, tc::audioBufferModeBalanced) == 0,
               "empty buffer list has no choice");
        check (tc::chooseBufferSizeForMode ({ 64 }, tc::audioBufferModeSafe) == 64,
               "short buffer list is clamped");
        check (tc::chooseBufferSizeForFrames (sizes, 128) == 96,
               "frame request picks the nearest available size");
        check (tc::chooseBufferSizeForFrames ({ 128, 256, 512 }, 256) == 256,
               "exact frame request wins");
        check (tc::chooseBufferSizeForFrames (sizes, 256) == 288,
               "frame request ties and rounds by distance");
        check (tc::chooseBufferSizeForFrames (sizes, 0) == 0,
               "zero frame request has no choice");
        check (tc::chooseBufferSizeForFrames ({}, 128) == 0,
               "empty frame request list has no choice");
    }

    //==========================================================================
    /* Reopen rule: an engine with input follows both devices; an output-only
     * engine ignores input changes. */
    {
        tc::AudioDeviceChoice choice;
        choice.inputId = 30;
        choice.outputId = 40;
        check (! tc::audioSelectionChanged (choice, 30, 40, true),
               "same selection with input does not reopen");
        check (tc::audioSelectionChanged (choice, 10, 40, true),
               "new USB input reopens the stream when input is on");
        check (! tc::audioSelectionChanged (choice, 10, 40, false),
               "output-only engine ignores an input change");
        check (tc::audioSelectionChanged (choice, 30, 20, false),
               "output change reopens an output-only engine");
    }

    //==========================================================================
    /* Input channel memory time does not depend on the device buffer size.
     * The same signal in 64-frame and 256-frame blocks must switch channels
     * at the same point. */
    {
        tc::InputSelector small;
        tc::InputSelector large;
        small.reset();
        large.reset();

        std::vector<float> silent (256, 0.0f);
        std::vector<float> guitar (256, 0.15f);
        const float* secondInput[2] = { silent.data(), guitar.data() };
        const float* firstInput[2] = { guitar.data(), silent.data() };

        for (int block = 0; block < 32; ++block)
            small.select (secondInput, 2, 64);
        for (int block = 0; block < 8; ++block)
            large.select (secondInput, 2, 256);

        int choseSmall = -1;
        int choseLarge = -1;

        for (int block = 0; block < 32; ++block)
            choseSmall = small.select (firstInput, 2, 64);
        for (int block = 0; block < 8; ++block)
            choseLarge = large.select (firstInput, 2, 256);

        check (choseSmall == 0, "small-buffer selector follows the guitar");
        check (choseLarge == 0, "large-buffer selector follows the guitar");
    }

    std::printf (failures == 0 ? "AUDIO DEVICE SELECT PASS\n" : "AUDIO DEVICE SELECT FAIL\n");
    return failures == 0 ? 0 : 1;
}
