# Pitch pedal models

The three built-in pitch blocks are modeled on real guitar pitch pedals. Each
model is original DSP code inspired by the pedal. It is not an official
capture, clone, or endorsement of the pedal maker. Tone Conquest is not
affiliated with any pedal maker named in its model metadata.

| Block | App name | Modeled on | Stage |
| --- | --- | --- | --- |
| `octaver` | OC-2 Octaver | Boss OC-2 Octaver | 47 |
| `pitchShifter` | PS-6 Harmonist | Boss PS-6 Harmonist | 48 |
| `whammy` | Whammy | Digitech Whammy | 49 |

Parameter ranges:

- Boss OC-2 Octaver: Dry, Sub Octave, Octave Up, Octave -2, Tone.
- Boss PS-6 Harmonist: Pitch, Fine Tune, Mode, Mix, Level.
- Digitech Whammy: Heel Pitch, Toe Pitch, Pedal Position, Mix, Level, Pedal Curve.

Every control changes the rendered output. The host test `tc_pitch_test`
covers controls 366-381, checks that each one changes the sound, checks that
every model produces a different response, and checks that every control ID is
tested.