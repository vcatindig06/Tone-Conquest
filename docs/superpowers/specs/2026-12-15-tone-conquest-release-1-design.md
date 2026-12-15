# Tone Conquest — Release 1 Design

Status: settled, ready for planning. Date: 2026-12-15.
Scope: Android-first playable rig.

## 1. Intent and why

Tone Conquest is a guitar tone app. Someone plugs a guitar into an Android phone and hears a full rig: gate, drive, amp, cab, EQ, delay, reverb.

The tone is the product. A rig builder with no sound is only a drawing. So release 1 makes sound. The 2x8 signal grid, the artist-style rigs, and the desktop builds come later, over the same engine.

## 2. Goals for release 1

1. Play a guitar through a fixed chain on Android with a latency a player does not feel.
2. Use a USB audio interface as the main guitar input.
3. Load `.nam` amp models and `.wav` impulse responses from device storage.
4. Save, name, and load presets.
5. Ship a tuner, a metronome, tap tempo, and input gain.
6. Look like the agreed theme: slate navy panels, cool grey labels, cyan signal path.
7. Make sound on first run, with no files to find first.

## 3. Non-goals for release 1

- The 2x8 grid, row linking, send and return blocks.
- Windows and iOS builds.
- MIDI mapping.
- Movable cab microphones, stereo IRs.
- Transpose and Doubler.
- Accounts, cloud sync, preset sharing.
- Recording or re-amping.
- Paid tier or store work.

## 4. Anti-goals

These make release 1 a failure even if it runs:

- Audio drops, clicks, or a latency the player feels as a delay.
- An amp model that only works at one sample rate and breaks at another.
- A UI that stutters while audio plays.
- Any use of another maker's rig names, art, or presets.

## 5. Constraints

- Android API 26 or newer. Audio path through Oboe, which JUCE uses on Android.
- The main input is a USB audio interface in Class Compliant mode. Android 8 or newer has USB audio host support.
- The engine follows the interface's sample rate. A 44.1 kHz interface is resampled to 48 kHz internally.
- The phone's own mic and headset input stay available as a fallback input source, for tuning and for testing on a phone with no interface.
- Input and output both come from the interface when it has both. If it has no output, or the user picks otherwise, monitoring goes to the phone's headset, then the speaker.
- The app must state that a USB-C adapter or a powered hub may be needed. Some phones limit USB power.
- The playback buffer is 128 or 256 frames. The user picks the trade-off in Settings.
- I cannot test audio in this machine. Latency and sound must be checked on real phones.
- Release 1 is free and closed source. Licence: JUCE Starter. See section 11.

## 6. Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| All-JUCE app (C++ UI) | One codebase and no bridge, but the UI takes longer and the Android look and text quality are weaker | Rejected |
| Web UI over a native audio shell | Fast UI work, but a browser or web view cannot meet the latency target | Rejected |
| Flutter UI over a C++ engine | Two languages and a bridge to maintain, but the UI matches the theme and the engine is fast and portable | **Chosen** |
| Rust engine (`cpal` + `nam-rs`) instead of JUCE | No licence cost, but more setup work for convolution and device handling | Fallback only |

## 7. Architecture

Three layers.

1. **Flutter UI (Dart).** Screens, controls, presets, file picking. No audio work.
2. **Bridge.** A small C interface: start, stop, set parameter, load model, load IR, list audio devices, read meters and tuner pitch. Calls go over a platform channel with a binary payload.
3. **C++20 engine.** A static library. JUCE modules for the audio device, filters, delay, and convolution. The MIT NAM core with Eigen for the amp model.

Threads: one audio thread, no allocation and no locks in it, with pre-allocated buffers. Parameter changes arrive through a lock-free queue. File loading runs on a worker thread and swaps models in at a block boundary.

## 8. Signal chain, block by block

| Block | Release-1 behaviour | Controls |
|---|---|---|
| Input | Input source picker, gain trim, input meter, resample to 48 kHz | USB interface or phone input; gain −24 to +24 dB |
| Gate | Simple gate with hysteresis | Threshold, decay |
| Drive | One overdrive made in code, with tone shaping | Drive, tone, level, bypass |
| Amp | The built-in clean amp, or one `.nam` model; input and output trim | Gain, bass, mid, treble, presence, level |
| Cab | Loads one mono `.wav` impulse response; convolution | IR choice, low cut, high cut, level |
| EQ | 9-band graphic plus low-pass and high-pass | 9 bands ±12 dB, filters |
| Delay | Digital delay with stereo spread | Time or tap, feedback, mix |
| Reverb | One algorithm reverb | Size, damping, mix |
| Output | Limiter and output level | Level |

Every block has a bypass. Order is fixed. The gate and the limiter are always on.

**Default tone.** The app ships with a working rig, so the first run makes sound.

- **Built-in clean amp.** A code-modelled clean channel, written in C++. A soft-clipping input stage, a tone stack with bass, mid, treble, and presence, and an output level. It runs at 2x oversampling. It is our own design, so it carries no brand name and no licence risk.
- **Generated cab impulse.** A short cabinet-style impulse response, made by a script in the repo. The same script gives the same file every time, so the file is ours and its source stays in the project.
- **Fallback.** The built-in amp is also the fallback. If a preset points to a missing or broken `.nam` file, the amp block switches to the built-in clean amp and shows a notice. The app never goes silent.

The `.nam` loader stays the main path. The built-in amp is the floor, not the ceiling.

## 9. Screens

1. **Rig.** One screen. The eight blocks sit in a horizontal chain strip. Tap a block to open its panel below. The active chain line is cyan; inactive blocks are cool grey.
2. **Presets.** A list with search, save, rename, delete, and a default preset.
3. **Tools.** Tuner, metronome, tap tempo, input gain. The tuner reads the input before the chain, so a bypassed rig still tunes. The metronome runs outside the signal chain and does not sync to the delay in release 1.
4. **Settings.** Input and output device picker, showing the current USB device name, its sample rate and buffer; buffer size; IR folder; about; the licence note; the trademark disclaimer.

## 10. Data formats

- **Amp model:** the NAM `.nam` file, unchanged. Show only the name in the model's metadata. The built-in amp and the generated impulse response are app assets; they are not user files and cannot be deleted from the app.
- **Cab:** mono `.wav` impulse response, 44.1 or 48 kHz, resampled on load.
- **Preset:** JSON, versioned. Holds the block bypass flags, every parameter value, the model path and IR path, and the preset name. If a model or IR is missing, the preset still loads, that block turns off, and the app shows a notice.
- **Storage:** models, IRs, and presets live in the app's own folder. The user picks a file with the Android document picker. The app copies it in and keeps the source name for display. This avoids permission problems on Android 10 and newer.

## 11. Licence tier

Release 1 is free and closed source. That puts it on the JUCE **Starter** licence: free, with a revenue or funding limit of $20,000 a year. Two things follow.

1. If the app ships under your own name and makes no money, Starter holds with no payment.
2. If it ships under a company name, that company's whole revenue counts, not just this app's revenue. Then the tier is **Indie**: $800 once for a perpetual licence, or $40 per user per month. Pro ($3,500 once) applies only above $300,000 a year.

Plan for Starter now. Budget $800 once if the app ever ships under a business name or passes the limit. Keep the NAM core's MIT notice either way.

The only thing that can move the tier later is a paid tier for the app.

## 12. Trademark rules for release 1

| Do not use | Use |
|---|---|
| Archetype, Plini X, Nolly X, Gojira X, Cory Wong X, Tim Henson X, John Mayer X, Misha Mansoor X | Original rig names: Foundry Clean, Ember Drive, Iron Chorus |
| Fortin, Soldano, Mesa Boogie, Tone King, Morgan, Darkglass, Parallax | Tone words: American High Gain, British Crunch, Boutique Clean, Bass Tube |
| AM3, AM4, X-tier | Drop until a licence and a clear meaning exist |

More rules:

- Keep the `.nam` format name. Do not put NAM in the app name, and do not imply the NAM project endorses the app. Keep its MIT notice.
- Use only your own captures, or captures with a licence that allows commercial use.
- Do not copy another maker's knob art, screens, or preset names.
- Put this line in Settings: "Tone Conquest is not affiliated with or endorsed by any amplifier, pedal, or software maker named in its model metadata."

## 13. Performance targets

- No dropped audio in a 10-minute play test on three phones: one low-end, one mid, one flagship.
- Round-trip latency under 15 ms at 128 frames and under 25 ms at 256 frames with a USB interface.
- Phone input has its own, looser target: under 30 ms at 256 frames.
- UI stays at 60 frames per second while audio runs.
- One amp model plus a cab uses under 25% of one CPU core on the mid phone.

## 14. Cut list, release 2 and later

**Release 2.** The 2x8 grid with row linking, input and output blocks, lane outputs, send and return loops, utility blocks (gates, gain, volume and pan, master and parametric EQs), adaptive gate, MIDI mapping, preset, stomp and scene modes, stereo and dual-IR cabs, movable mics.

**Release 3.** Windows build, then iOS. Transpose and Doubler. Both need a pitch engine.

**Later.** More drives (compressor, wah, octaver, fuzz), bass rigs, original artist-style rigs, preset sharing.

## 15. Definition of done for release 1

A signed Android build that:

- loads a `.nam` model and an IR, and also plays its built-in clean amp with the generated impulse response,
- plays a guitar through all eight blocks from a USB interface with no drops,
- saves and reloads a preset,
- shows a working tuner and metronome,
- carries the licence note and the disclaimer, and no trademarked names.

## 16. Calls made in this design

- Release 1 has one drive pedal, not a family of pedals. It proves the chain faster.
- The gate and the limiter are fixed, not optional blocks. They protect the sound on a phone speaker.
- Presets store file paths, not embedded audio. Preset files stay small.
- The drive is built in code, not as a NAM capture. There is no extra file to ship.
- The phone input fallback stays in. Without it, anyone testing without an adapter cannot hear anything.
- Latency targets split by input source, because a USB interface and a phone input behave differently.
- The built-in clean amp and the generated impulse response carry the first-run sound. They are ours, with no brand names and no third-party licence.

## 17. Resolved questions

- 2026-12-15: the USB audio interface is the main input. The phone input is the fallback.
- 2026-12-15: release 1 is free. Licence tier follows in section 11.
- 2026-12-15: release 1 ships an original code-modelled clean amp and one generated impulse response as the default tone, so it makes sound on first run.

## 18. Left to the builder

Order of work, file layout, and the exact bridge signature are the builder's to plan. The plan follows this document.

Settled during the builder check, so the plan does not need to ask again:

- The app id is `app.toneconquest`. The debug and release signing keys are the builder's to make.
- Target Android 15, minimum API 26. Flutter stable channel and JUCE 9.
- The drive block oversamples before it clips, to keep the top end clean.
- The cab runs true stereo convolution even though the IR is mono, because the delay and reverb place the stereo image later in the chain.
- Latency is measured with a loopback test on a real interface, not a nominal figure from the buffer size.
