# Tone Conquest Release 1 — Execution Plan

Date: 2026-12-15.
Design doc: [release-1 design](../specs/2026-12-15-tone-conquest-release-1-design.md).
Target: a free Android APK that plays a guitar through the fixed chain.

## How to read this plan

The work runs in nine phases. Each phase ends with an APK you can install on a phone and a checkpoint you can test by ear or by eye. Do not start the next phase until the checkpoint passes on a real phone.

The order is: sound first, then control, then looks. A chain that sounds right but looks plain is worth more than a pretty rig that clicks.

Two rules for every phase:

1. No work on the audio thread that takes memory or locks.
2. Every phase adds a line to the manual test list, so the check grows with the app.

## Repo layout the plan creates

```
app/                     Flutter app (UI only)
bridge/                  Kotlin platform channel + Dart side
engine/                  C++20 engine, static library
engine/src/dsp/          one file per block
engine/src/nam/          NAM core wrapper
engine/include/tc_api.h  the C interface
tools/                   IR generator, loopback check, test signals
docs/superpowers/        specs and this plan
```

## Phase 0 — Toolchain

Goal: a phone can install an empty Flutter app with the C++ library linked in.

Work:

- Install JDK 17, the Android SDK (platform 35, build tools), the Android NDK, CMake, and the Flutter stable channel.
- Create the Flutter app in `app/` with the id `app.toneconquest`, minimum API 26, target API 35.
- Create `engine/` as a CMake project that builds a static library. Add JUCE 9 as a submodule. Build the Android target with the NDK toolchain.
- Write `tools/build_android.sh` so one command builds the engine for arm64 and armv7.

Check: `flutter doctor` clean, `./tools/build_android.sh` exits 0, `flutter build apk --debug` exits 0.

**Checkpoint 0 (phone):** the empty app opens on your phone and shows the theme colours.

## Phase 1 — Audio path

Goal: a sine wave goes in and comes out, with no drops.

Work:

- `engine/include/tc_api.h`: start, stop, set buffer size, list devices, set device.
- `engine/src/audio_device.cpp`: JUCE `AudioDeviceManager`, Oboe on Android. 48 kHz internal rate, 128 or 256 frames, one input and two output channels.
- `engine/src/engine.cpp`: the chain order as an empty list of blocks. A test-tone generator behind a flag, so Phase 1 can prove the path with no guitar.
- Resampler on the input when the device rate is not 48 kHz.

Check: the engine builds for arm64. A host build (`tools/build_host.sh`) plays the test tone on this machine, so you can hear it before a phone is ready.

**Checkpoint 1 (phone):** the app plays a steady 440 Hz tone through the USB interface for 10 minutes with no clicks or drops. Change the buffer between 128 and 256 and hear both run.

## Phase 2 — DSP blocks, one at a time

Goal: every block works alone, then together, in the fixed order.

Work, in this order (each is one file plus one test):

1. Input gain and meters (`input.cpp`).
2. Gate FX family:
   - Simple Gate: threshold, hysteresis and a smoothed gain envelope.
   - Utility Gate: threshold, attack, hold, release, range and adjustable hysteresis.
   - Adaptive Gate: RMS power detector with slower asymmetric noise-floor tracking; freeze floor updates while a note is open so a decaying note cannot raise its own threshold.
   - Sidechain Gate: RMS detector behind an internal high-pass tap; the filter remains detector-only and must still trigger reliably on the standard-tuning low-E fundamental.
   - Keep the four variants mutually exclusive in the Rig slot and expose current gate reduction in the parameter dock.
   - Guitar calibration: verify 82.41 Hz low-E sustain, pickup hum/noise rejection, and automatic closure after the note ends.
3. Drive family: one oversampled processor with selectable clean boost, transparent, mid-focused, asymmetric, hard-clip, and fuzz voicings. Gain, tone, and level remain continuous controls.
4. Amp voicings: clean, edge-of-breakup, overdriven, and lead. These are original, brand-neutral circuit-inspired voicings with gain, four-band tone shaping, and level.
5. Cab voicings: three brand-neutral cabinet responses, using the generated impulse and per-voicing low/high cuts. The IR is still a single mono source.
6. EQ family: graphic, parametric-contour, dynamic-contour, tone-stack, and vintage-contour modes over the native multi-band processor.
7. Delay family: digital, analog-style, tape-style, dual stereo, and slapback timing/feedback modes.
8. Reverb family: hall, plate-style stereo, spring-style stereo, shimmer-style, cloud, and blooming stereo voicings on the algorithmic reverb core.
9. Modulation family: chorus, flanger, phaser, tremolo, and vibrato.
10. Pitch family: octave, chromatic shift, and expression-style sweep using a granular dual-head shifter.
11. Routing: stereo width/split, bus balance/mix, and parallel dry/wet blend live on the master OUT node, so they do not consume an insert slot. Single-row/two-row view is a presentation option. The current audio graph remains a fixed serial chain; true independent parallel lanes and arbitrary split/merge routing are deferred.
12. Fixed output limiter with a -1 dBFS ceiling and master output level.

Each block takes parameters from a lock-free queue and reports its output level. The cab needs the generated IR, so write `tools/make_ir.cpp` in this phase: it renders a short cabinet-style impulse to `app/assets/ir/tone_conquest_default.wav`. Same input, same file, every run.

Cross-check each block: sine sweep in, look at the output on a plot from the host build. A block that adds a click at a parameter change goes back.

**Checkpoint 2 (phone):** verify all six compressor processors and all four gate variants; confirm the gate variants switch exclusively and report reduction. Verify Adaptive and Sidechain on standard low-E (82.41 Hz), retaining its decay and closing over pickup hum. Switch through all eight Drive voicings and test Gain/Tone/Level. Switch all four amp and three cab voicings, then all five EQ modes. Audition all five delay modes and six reverb voicings. Verify chorus/flanger/phaser/tremolo/vibrato, octave/chromatic/sweep pitch, stereo width/balance/parallel blend, and the fixed output limiter. Confirm every native stage bypass is audible, parameter changes do not click, and single-row/two-row layout retains all 16 visible slots.

## Phase 3 — NAM models

Goal: a real `.nam` file loads and plays, at any device rate.

Work:

- `engine/src/nam/nam_model.cpp`: wrap the MIT NAM core and Eigen. Load on a worker thread, swap in at a block boundary.
- Input and output trim per model. Sample-rate adaption: run the model at its own rate and resample around it, or resample the model at load. Pick one, write the reason in the file header.
- Failure path: a broken or missing file falls back to the built-in clean amp and sets a notice flag the UI can read.

Check: a known-good `.nam` file renders the same tone in the host build as in a reference player. A corrupt file falls back and never crashes.

**Checkpoint 3 (phone):** a guitar plays through a `.nam` model you loaded from storage. Switch between the built-in amp and the model with no click. Load a corrupt file and see the notice, with sound still coming out.

## Phase 4 — Bridge

Goal: the UI can change every parameter, and the UI thread never waits on audio.

Work:

- `bridge/`: a Kotlin `MethodChannel` with a binary payload, plus the Dart side in `app/lib/bridge/`. Commands: start, stop, set parameter, load model, load IR, list devices, set device, read meters, read tuner pitch.
- One parameter id table, generated from a single source file so C++ and Dart cannot drift.
- Meter and pitch data come back on a 30 Hz timer, not per audio block.

Check: a host test sets 10,000 parameters while audio runs, with no drop and no allocation on the audio thread.

**Checkpoint 4 (phone):** a debug screen with raw sliders moves every block parameter and the sound changes at once, with no zipper noise.

## Phase 5 — Rig screen and theme

Goal: the design's look, with the chain working under it.

Work:

- Theme in `app/lib/theme/`: slate navy `#0B1320` and `#1E293B`, cool grey `#94A3B8`, cyan `#38BDF8` and `#50ACB8`. Type scale, knob and slider widgets, one place for colour.
- Rig screen: the eight blocks in a horizontal chain strip, cyan line when on, grey when bypassed. Tap a block to open its panel below the strip. Scroll the strip, not the page.
- Block panels: input, gate, drive, amp, cab, EQ, delay, reverb, output. Each shows its own controls and its own bypass.
- Meters repaint at 30 Hz on their own layer, so the strip does not rebuild.

Check: `flutter analyze` clean. No widget rebuild on the audio thread's cadence.

**Checkpoint 5 (phone):** the whole rig is playable from one screen. You never need a second screen to change a tone. The UI stays smooth while audio runs.

## Phase 6 — Presets and files

Goal: save a tone, close the app, get it back.

Work:

- Preset JSON per the design, versioned. Store in the app folder.
- Presets screen: list, search, save, rename, delete, default preset.
- Document picker for `.nam` and `.wav`, copy into app storage, keep the source name for display.
- Missing-file behaviour per the design: block off, notice shown, app keeps playing.

Check: round-trip a preset with every parameter at a non-default value. Load a preset that points to a deleted file.

**Checkpoint 6 (phone):** build a tone, save it, kill the app, reopen, load it, and hear the same tone. Import a `.nam` and an IR through the picker.

## Phase 7 — Tools

Goal: tune and keep time without leaving the app.

Work:

- Tuner: pitch detection on the input, before the chain. Note name, cents, a needle. Works when the chain is bypassed.
- Metronome: outside the chain, own output mix, tempo 40 to 240, tap tempo.
- Input gain control in the tools screen.

Check: tuner reads a 110 Hz and a 440 Hz test tone to within 2 cents.

**Checkpoint 7 (phone):** tune a real guitar to within a couple of cents, and play to the metronome with the click audible over the rig.

## Phase 8 — Settings and the default tone

Goal: the app behaves on any phone and any interface.

Work:

- Settings: input and output device picker with the USB device name, its sample rate and buffer; buffer size; IR folder; about; the licence note; the trademark disclaimer line; the adapter and powered-hub note.
- First run: the built-in clean amp and the generated IR are loaded, so the app makes sound with no setup.
- Fallback and notice for broken files, wired to the UI.

**Checkpoint 8 (phone):** install fresh, connect the interface, play, with no setup step. Unplug the interface during play: the app must not crash and must say what happened.

## Phase 9 — Measure, polish, release build

Goal: meet the targets in the design doc.

Work:

- `tools/loopback_check`: measure round-trip latency with a real interface. Record the figure per phone.
- Performance pass on three phones: one low-end, one mid, one flagship. Measure drops over a 10-minute play and CPU use with the amp plus cab.
- Fix what fails the targets. Nothing else.
- Release signing, `flutter build apk --release`, and a final check of the rename table and the disclaimer in the built app.

**Checkpoint 9 (phone):** no drops in 10 minutes, latency inside the targets, disclaimer present, no trademarked names in the app, presets and models still load.

## Checkpoint summary

| # | Phase | What you test on the phone |
|---|---|---|
| 0 | Toolchain | Empty app opens in the theme |
| 1 | Audio path | Steady tone for 10 minutes, no clicks |
| 2 | DSP | Guitar plays through the default tone; each block audible |
| 3 | NAM | Loaded model plays; corrupt file falls back |
| 4 | Bridge | Raw sliders change the sound with no zipper noise |
| 5 | UI | Full rig on one screen, smooth while audio runs |
| 6 | Presets | Save, kill, reopen, reload, same tone |
| 7 | Tools | Tuner and metronome usable |
| 8 | Settings | Fresh install plays with no setup |
| 9 | Release | Targets met, disclaimer present, names clean |

## What this plan does not cover

- Arbitrary reorderable 2x8 graph, independent parallel lanes, true split/merge routing, MIDI, Windows, iOS, and advanced pitch/time-stretch algorithms remain later-release work. The current single-row option is only a presentation mode over the existing fixed chain.
- Store listing and paid work: release 1 is free, so no store work.
- Sound quality beyond "correct": tone taste needs your ears, and I cannot hear audio in this machine. Each checkpoint puts that judgement on your phone.

## Risks and what to do about them

| Risk | Sign | Action |
|---|---|---|
| USB host quirks on some phones | Interface not found, or found but silent | Keep the phone input fallback, and log the device list into the Settings screen |
| Latency too high on one phone | Player feels a delay | Ship 128-frame default on that device, and show the measured figure |
| NAM model too heavy on a low-end phone | Drops with a big model | Load models in a lower precision path, and cap the model size with a clear message |
| Bluetooth headsets bypass the rig | Sound goes to the wrong place | Detect the route and warn once; never claim Bluetooth works for playing |
| JUCE licence step at release | Paid tier or a company name appears | Switch to the Indie licence before shipping that build |
