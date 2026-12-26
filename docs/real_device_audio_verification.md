# Real-device audio verification checklist and instrumentation plan

This document covers checks that need a real Android device and a real audio
interface. The host stability test (`engine/tests/stability_test.cpp`) covers
the offline engine only. Use both together.

## 1. Test setup

- Android device with USB audio support.
- USB audio interface with a known input and output.
- Guitar or signal source for the input.
- Headphones or speakers on the interface output.
- Debug and Release builds of the app.
- A quiet room and a fixed input gain setting.

Record these before each run:

- Device model and Android version.
- Audio interface model and firmware.
- Sample rate and buffer size shown in the app.
- App build type and commit hash.
- Input source and gain setting.

## 2. Verification checklist

Run each item in Debug and Release. Mark each item as Pass, Fail, or Blocked.

### Connection and recovery

- [ ] First launch with no audio interface: the app shows "No audio interface detected".
- [ ] Tap search: the app shows "Searching for audio devices".
- [ ] Deny USB audio permission: the app shows "Request USB audio access".
- [ ] Grant permission and connect the interface: the app shows the device name and connection status.
- [ ] During startup: the app shows "Preparing audio engine".
- [ ] After startup: the app shows "Audio engine ready".
- [ ] Connect an unsupported device: the app explains the incompatibility.
- [ ] Unplug the interface during playback: the app shows "Connection lost" and a recovery action.
- [ ] Force an audio error: the app explains the issue and offers recovery.
- [ ] Recover from each failure without restarting the app.

### Audio input and output

- [ ] Input peak level is visible and follows the real input.
- [ ] Input clipping count stays at 0 with normal playing.
- [ ] Output peak level is visible and follows the real output.
- [ ] Output clipping count stays at 0 with the safety limiter on.
- [ ] Output stays below 0 dBFS with the safety limiter on.
- [ ] The safety limiter switch changes the output as expected.
- [ ] Tuner reads the correct note and frequency.
- [ ] Metronome stays in time with the audio output.

### Performance and stability

- [ ] CPU use stays below 50% of one core in Release with a full chain.
- [ ] CPU use stays below 80% of one core in Debug with a full chain.
- [ ] Buffer underrun count stays at 0 during a 30-minute session.
- [ ] Average block processing time stays below the block budget.
- [ ] Maximum block processing time stays below the block budget.
- [ ] App memory (PSS) is stable over a 30-minute session.
- [ ] No non-finite samples are reported.
- [ ] Output level does not grow over a 30-minute session.
- [ ] No crash, freeze, or audio drop occurs during the session.

### Repeated changes

- [ ] Run 100 preset changes while audio is running.
- [ ] Run 100 scene changes while audio is running.
- [ ] Run 100 stomp changes while audio is running.
- [ ] Change parameters and bypass states during playback.
- [ ] Output peak stays within the safety range after all changes.
- [ ] No non-finite samples are reported after all changes.
- [ ] Scenes and stomps are restored after an app restart for each preset.

### Screen and layout checks on device

- [ ] Check 360x640, 640x360, 800x480, and 1280x800 layouts.
- [ ] Tuner and metronome content is visible without scrolling.
- [ ] Parameter names are not cut off.
- [ ] Scene color palette works with touch.
- [ ] Undo and redo work in the rig and scene screens.

## 3. Instrumentation plan

### Engine metrics to expose

Add or confirm these values on the engine method channel:

| Metric | Type | Meaning |
| --- | --- | --- |
| `cpuLoadPercent` | double | Audio callback CPU use, percent of one core. |
| `memoryUsagePercent` | double | Current engine memory use, percent. |
| `takeInputPeakLevel` | double | Peak input since the last read, linear 0..1. |
| `takePeakLevel` | double | Peak output since the last read, linear 0..1. |
| `takeFeedbackLevel` | double | Feedback detector level. |
| `inputClipCount` | int | Input samples at or above 0.99 since the last read. |
| `outputClipCount` | int | Output samples at or above 0.99 since the last read. |
| `bufferUnderrunCount` | int | Audio blocks that missed their deadline. |
| `maxBlockTimeMs` | double | Longest audio block processing time since the last read. |
| `avgBlockTimeMs` | double | Average audio block processing time since the last read. |
| `nonFiniteSampleCount` | int | Samples that were NaN or infinite. |
| `sessionSeconds` | double | Audio time since the engine started. |

Keep the existing peak methods. Add the counters as reset-on-read values so a
sampler can collect one interval at a time.

### App-side sampler

Add a debug-only sampler that runs once per second while the engine is ready:

1. Read all metrics from the method channel.
2. Read Android memory with `Debug.MemoryInfo` (PSS) through a method channel call.
3. Write one CSV row with a timestamp.
4. Keep the last 3600 rows in memory and write them to app storage on stop.

CSV columns:

`time_s, cpu_percent, pss_kb, input_peak, output_peak, input_clips, output_clips, underruns, avg_block_ms, max_block_ms, non_finite, session_s`

Add a Settings action to start and stop the sampler and to share the CSV file.
Keep this action in debug and profile builds only.

### Test scenarios

Run these scenarios with the sampler active:

1. Idle session: 30 minutes, no input.
2. Normal playing: 30 minutes with a full effect chain.
3. Hot input: raise input gain until the input clips, then lower it.
4. Repeated preset changes: 100 changes.
5. Repeated scene changes: 100 changes.
6. Repeated stomp changes: 100 changes.
7. Hot output: enable drive and boost, then check the safety limiter.
8. Device unplug and reconnect: repeat 10 times.
9. Permission deny and grant: repeat 5 times.
10. Screen rotation and size changes during playback.

### Pass and fail rules

- Fail if any underrun occurs during normal playing.
- Fail if any output clip occurs with the safety limiter on.
- Fail if any non-finite sample occurs.
- Fail if average or maximum block time exceeds the block budget.
- Fail if PSS grows by more than 20 MB after the first 5 minutes of a 30-minute session.
- Fail if the app crashes, freezes, or loses audio without recovery.
- Record CPU use and peak levels for every scenario.

### Reporting template

For each run, record:

- Device, Android version, interface, sample rate, buffer size, build type, commit.
- Scenario name and duration.
- CPU average and maximum.
- PSS start, 5-minute value, and end value.
- Input peak and input clip count.
- Output peak and output clip count.
- Underrun count.
- Average and maximum block time.
- Non-finite sample count.
- Result: Pass or Fail, with notes.
