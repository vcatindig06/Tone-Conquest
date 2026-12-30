/* Tone Conquest engine — audio device catalogue and selection rules.
 *
 * This file has no JUCE or platform dependency, so the host tests can include
 * it directly and check every rule without a sound card.
 *
 * A device id is an opaque positive integer. On Android the engine builds it
 * from the device name so it stays the same across scans and hot-plug events.
 * The selector uses the id only to match the pinned choice and the list.
 */

#ifndef TC_AUDIO_DEVICE_SELECT_H
#define TC_AUDIO_DEVICE_SELECT_H

#include <cctype>
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace tc
{
    struct AudioDevice
    {
        int id = -1;
        std::string name;
        bool isInput = false;
        bool isUsb = false;
        bool isDefault = false;
    };

    struct AudioDeviceChoice
    {
        int inputId = -1;
        int outputId = -1;
        bool usedUsbInput = false;
        bool usedUsbOutput = false;
    };

    /* Android AudioDeviceInfo type constants for USB devices. */
    inline bool isUsbAudioDeviceType (int androidType)
    {
        return androidType == 11  /* TYPE_USB_DEVICE */
            || androidType == 12  /* TYPE_USB_ACCESSORY */
            || androidType == 22; /* TYPE_USB_HEADSET */
    }

    /* JUCE names Android Oboe devices as "<product> USB device" and so on.
     * Treat any device name that names USB as a USB interface. */
    inline bool isUsbAudioDeviceName (std::string_view name)
    {
        std::string lower;
        lower.reserve (name.size());
        for (const char c : name)
            lower.push_back (static_cast<char> (std::tolower (static_cast<unsigned char> (c))));

        return lower.find ("usb") != std::string::npos;
    }

    /* Stable positive id from the device name and its direction. The direction
     * byte keeps an input and an output with the same name on different ids. */
    inline int audioDeviceIdFromName (std::string_view name, bool isInput)
    {
        std::uint32_t hash = 2166136261u;

        const auto feed = [&hash] (unsigned char value)
        {
            hash ^= value;
            hash *= 16777619u;
        };

        feed (isInput ? 'i' : 'o');
        for (const unsigned char c : name)
            feed (c);

        const int id = static_cast<int> (hash & 0x7fffffffu);
        return id == 0 ? 1 : id;
    }

    inline const AudioDevice* findAudioDevice (const std::vector<AudioDevice>& devices, int id, bool isInput)
    {
        if (id < 0)
            return nullptr;

        for (const auto& device : devices)
            if (device.isInput == isInput && device.id == id)
                return &device;

        return nullptr;
    }

    /* Choose one input and one output from the device list.
     *
     * pinnedInputId and pinnedOutputId are the user's choices, or -1 for
     * automatic. A pinned id stays selected while that device is present.
     * An automatic choice prefers a USB interface, then the system default.
     * The output follows a USB input with the same product name when one is
     * present, so a single USB interface is used for both directions. */
    inline AudioDeviceChoice chooseAudioDevices (const std::vector<AudioDevice>& devices,
                                                 int pinnedInputId,
                                                 int pinnedOutputId,
                                                 bool preferUsb = true)
    {
        std::vector<const AudioDevice*> inputs;
        std::vector<const AudioDevice*> outputs;

        for (const auto& device : devices)
            (device.isInput ? inputs : outputs).push_back (&device);

        const auto firstUsb = [] (const std::vector<const AudioDevice*>& list) -> const AudioDevice*
        {
            for (const auto* device : list)
                if (device->isUsb)
                    return device;

            return nullptr;
        };

        const auto firstDefault = [] (const std::vector<const AudioDevice*>& list) -> const AudioDevice*
        {
            for (const auto* device : list)
                if (device->isDefault)
                    return device;

            return list.empty() ? nullptr : list.front();
        };

        const AudioDevice* input = findAudioDevice (devices, pinnedInputId, true);
        if (input == nullptr)
        {
            input = preferUsb ? firstUsb (inputs) : nullptr;
            if (input == nullptr)
                input = firstDefault (inputs);
        }

        const AudioDevice* output = findAudioDevice (devices, pinnedOutputId, false);
        if (output == nullptr)
        {
            if (preferUsb)
            {
                if (input != nullptr && input->isUsb)
                {
                    for (const auto* device : outputs)
                    {
                        if (device->name == input->name)
                        {
                            output = device;
                            break;
                        }
                    }
                }

                if (output == nullptr)
                    output = firstUsb (outputs);
            }

            if (output == nullptr)
                output = firstDefault (outputs);
        }

        AudioDeviceChoice choice;
        if (input != nullptr)
        {
            choice.inputId = input->id;
            choice.usedUsbInput = input->isUsb;
        }
        if (output != nullptr)
        {
            choice.outputId = output->id;
            choice.usedUsbOutput = output->isUsb;
        }
        return choice;
    }

    /* True when the open stream must reopen for a new device choice.
     * An engine that runs without input (output-only) only follows the output
     * device, so input plug events do not make it reopen for no reason. */
    inline bool audioSelectionChanged (const AudioDeviceChoice& choice,
                                       int activeInputId,
                                       int activeOutputId,
                                       bool wantInput)
    {
        if (choice.outputId != activeOutputId)
            return true;

        return wantInput && choice.inputId != activeInputId;
    }
}

#endif /* TC_AUDIO_DEVICE_SELECT_H */
