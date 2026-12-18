# Tone Conquest — Manual Device Checklist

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

Host tests verify the tuner against a synthetic 440 Hz tone and verify metronome timing, stereo linkage, and stop behaviour. The listening and input-routing checks above still require a real device.
