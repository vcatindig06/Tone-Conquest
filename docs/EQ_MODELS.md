# EQ pedal models

The EQ blocks use original DSP models written in code. Each one follows the
response of a real-world EQ pedal: its bands, filters and level controls. They
are not official captures or endorsed by the pedal makers. Tone Conquest is not
affiliated with any pedal maker named in its model metadata.

| Block id | Stage | Real-world pedal | Key controls and behaviour |
| --- | --- | --- | --- |
| `eq_parametric` | 8 | Source Audio EQ2 Programmable Equalizer | Eight fully parametric bands. Each band has Type (Peak, Low Shelf, High Shelf, Low Pass), Frequency (20 Hz to 20 kHz), Gain, Q and Bypass. Output sets the overall level. |
| `eq_dynamic` | 29 | Origin Effects M-EQ Driver | Frequency, Gain, Q, Threshold, Dynamic Range, Attack, Release, Output. A frequency band has a static boost or cut plus an adaptive cut that grows when the playing level passes the threshold. |
| `eq_tonestack` | 30 | GFI System Enieqma | Bass, Mid, Treble, Presence, Depth, Output. Follows the pedal's classic amp tone-stack mode: bass shelf, mid peak, treble shelf, presence shelf and low depth shelf. |
| `eq_vintage` | 31 | Origin Effects EQDELUXE | Low Frequency, Low Boost, Low Attenuation, High Frequency, High Boost, Bandwidth, Output. Separate overlapping low boost and low cut shelves give the Pultec-style low-end trick, the high shelf lifts the top end, the mid bell uses the bandwidth control, and a gentle push-pull saturation stage adds vintage colour. |

The host test `engine/tests/eq_test.cpp` checks every control on every EQ block.
Each control must change the rendered output and each Output control must raise
the RMS level. Tone direction checks confirm that bass, mid, treble, presence,
depth, low boost, low cut and high boost move the sound in the expected
direction. The four pedal models must also differ from each other.
