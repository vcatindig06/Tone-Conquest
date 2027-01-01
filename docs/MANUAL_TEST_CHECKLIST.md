# Tone Conquest — Manual Device Checklist

## Rig Workspace polish

- [ ] Open Rig and confirm the signal chain uses the full workspace width without a permanently visible FX Library rail.
- [ ] Open the FX chooser from the toolbar plus button and from an empty grid slot.
- [ ] Search across effect names, model names, and categories; clear the query and switch families.
- [ ] Confirm each FX block has a family color, a clear enabled/bypassed indicator, and a restrained hover/selection highlight.
- [ ] Drag an effect to an empty slot and to an occupied slot; confirm blocks move/swap and the input slot remains fixed.
- [ ] Confirm the target slot highlights before dropping and the dragged block remains legible.
- [ ] Confirm the main and parallel signal lanes are visibly connected; close and reopen a branch and check its wire state.
- [ ] Use Undo and Redo after moving or removing an effect.
- [ ] Resize the parameter dock with its handle and close it without changing the selected block's parameters.

## Preset, scene, and stomp workflow

- [ ] In Preset mode, step through the 1A–10A preset slots, select banks A–H, save, rename, and load a preset.
- [ ] In Scene mode, select an empty bank to capture a snapshot, change parameters or bypass states, then load the saved scene.
- [ ] Confirm saved scene banks have a distinct indicator and the active scene remains highlighted.
- [ ] Recall a saved scene, force-close and relaunch the app, and confirm its recalled parameter and bypass states—not the pre-recall values—are restored.
- [ ] In Stomp mode, toggle switches A–H and confirm their assigned effects enable/bypass together.
- [ ] Confirm the default Cab and EQ switches target all matching blocks in those families, including rigs with multiple Cab or EQ blocks.
- [ ] Assign and unassign an effect from the switch assignment dialog; save and reload the preset to verify assignments persist.

## Tools milestone — tuner and metronome

Run these checks on a phone with a USB audio interface or supported input device after installing the debug APK.

- [ ] Open Tools and confirm the tuner is listening to the currently selected input channel.
- [ ] Tune open guitar strings E2, A2, D3, G3, B3, and E4; compare against a trusted tuner.
- [ ] Confirm the tuner returns to “Play a note to tune” between notes and does not remain latched to the previous pitch.
- [ ] Change the guitar input channel in Settings and verify the tuner follows the new selection.
- [ ] Confirm the tuner measures the dry input before gate, amp, and effects, including when the rig is bypassed.
- [ ] Start the metronome at 40, 120, and 240 BPM and confirm the click interval follows the displayed tempo.
- [ ] Use Tap tempo and confirm the displayed BPM follows repeated taps within the supported range.
- [ ] Raise and lower click level; confirm the click changes without changing guitar output gain.
- [ ] Confirm the click remains audible with every rig block bypassed and does not pass through delay or reverb.
- [ ] Stop the metronome and confirm the click stops immediately.
- [ ] Switch between Rig, Community, Library, Settings, and Tools while the metronome runs; confirm it continues until explicitly stopped.
- [ ] Stop the audio engine and confirm both tools become silent without crashing the app.

Host tests verify the tuner against a synthetic 440 Hz tone and verify metronome timing, stereo linkage, and stop behaviour.


## Native split/merge routing
- [ ] Confirm all eight parallel-lane slots appear below the main lane; the branch add control sits at the split junction.
- [ ] Put a gain block in main-lane column 1 and a volume block in the parallel branch; confirm the branch receives the post-split main signal.
- [ ] Move the main-lane gain to column 5; confirm the branch no longer inherits that post-split gain.
- [ ] Bypass or remove every block in a branch; confirm the branch stops contributing at its merge node.
- [ ] Route the main and branch outputs to different buses; confirm each lane reaches only its selected output.
- [ ] Open the mixer and lower its Output level; confirm both rows get quieter. Set Output to 0 and confirm the rig is silent.
- [ ] Enable Mute; confirm the output is silent without stopping the audio engine.
- [ ] With a split and equal centered levels, enable Phase B; confirm the branch and main path cancel at the mixer. Disable Phase B and confirm the sound returns.
- [ ] Save and reload a preset with mixer output level, Phase B, and Mute set; confirm all three values return.

## NAM capture library and lifecycle
- [ ] Import a valid mono `.nam` capture, including an uppercase `.NAM` extension or long source filename; confirm it appears in Library with a normalized name, file size, and selected state.
- [ ] Import an invalid extension or malformed model; confirm the error is visible and the existing active capture remains selected.
- [ ] Open NAM model details and confirm the capture's expected sample rate, channel contract, arbitrary-rate support, and current-engine compatibility without changing the active capture.
- [ ] Load a previously imported capture from Library without reopening the document picker.
- [ ] Delete an inactive capture and confirm the active capture remains loaded.
- [ ] Delete the selected capture; confirm it unloads first and the NAM block reports no capture loaded.
- [ ] Restart the app and confirm the selected capture is restored before audio starts.
- [ ] Change audio device/sample rate and confirm an incompatible capture falls back safely without crashing.
- [ ] Confirm the Library distinguishes a saved/selected capture from a capture actually loaded in the engine; retry loading after a device-rate fallback.
- [ ] Replace a capture while audio is running; confirm a clean block-boundary model handoff.

## Latency loopback

- [ ] Wire one audio interface output to one interface input with a loopback cable.
- [ ] Run `tools/loopback_check.sh` with the phone connected over ADB.
- [ ] Confirm the CSV records results for 128 and 256 frame requests and the actual frame counts.
- [ ] Compare the measured medians with the latency targets in `docs/LATENCY_LOOPBACK.md`.
- [ ] Copy the CSV to `docs/loopback_results/` and add the phone to the summary table.

## Android stereo pan regression

- [ ] Run `StereoPanDeviceTest` on an Android emulator or a stereo-capable Android output device.
- [ ] Confirm the test detects at least two output channels before measuring the stereo chorus.
- [ ] At full-left pan, confirm left-channel output remains above the noise floor and right-channel output is effectively silent.
- [ ] At center pan, confirm both channels remain active and retain distinct stereo content rather than collapsing to mono.
- [ ] At full-right pan, confirm right-channel output remains above the noise floor and left-channel output is effectively silent.
- [ ] Repeat on a physical stereo audio interface when available; emulator output-channel validation does not replace end-to-end hardware listening.
