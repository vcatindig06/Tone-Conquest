# Drive pedal models

The drive blocks use original DSP models written in code. Each one follows the
circuit behaviour of a real-world pedal: its gain, clipping and tone controls.
They are not official captures or endorsed by the pedal makers. Tone Conquest
is not affiliated with any pedal maker named in its model metadata.

| Block id | Stage | Real-world pedal | Key controls and behaviour |
| --- | --- | --- | --- |
| `drive` | 4 | Ibanez Tube Screamer TS808 | Drive, Tone, Level, Mid Push. Mid-focused pre-emphasis, asymmetric soft diode clipping, tone low-pass. |
| `drive_gold` | 23 | Klon Centaur | Gain, Treble, Output, Clean Blend, Headroom. Clean path mixes with a clipped path; treble shelf and clipping ceiling. |
| `drive_timmy` | 24 | Paul Cochrane Timmy Overdrive | Drive, Tone, Presence, Clipping, Level. Transparent op-amp clipping with three clipping shapes. |
| `drive_rat` | 25 | Pro Co RAT 2 | Distortion, Filter, Volume, Clipping. High-gain clipping into a low-pass Filter; higher Filter is darker. |
| `drive_vintage_fuzz` | 26 | Dallas Arbiter Fuzz Face | Fuzz, Tone, Volume, Bias, Cleanup. Feedback fuzz clipping, bias shift, guitar-volume cleanup, tone roll-off. |
| `drive_sustain_fuzz` | 27 | Electro-Harmonix Big Muff Pi | Sustain, Tone, Compression, Texture, Level. Two clipping stages into a bass/treble tone stack with a mid scoop. |
| `drive_clean_booster` | 28 | Xotic RC Booster | Boost, Bass, Treble, Headroom, Output. Clean op-amp boost with bass and treble shelves and a headroom ceiling. |

The host test `engine/tests/drive_test.cpp` checks every control on every drive
block. Each control must change the rendered output, and each level control
must raise the RMS level. Each Tone, Treble and Presence control must raise
the high-end energy relative to the low end when turned up. The RAT Filter is
a low-pass, so turning it up must lower the high-end energy instead.
