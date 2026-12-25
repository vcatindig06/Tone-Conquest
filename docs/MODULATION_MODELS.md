# Modulation pedal models

The five built-in modulation blocks are modeled on real guitar modulation
pedals. Each model is original DSP code inspired by the pedal. It is not an
official capture, clone, or endorsement of the pedal maker. Tone Conquest is
not affiliated with any pedal maker named in its model metadata.

| Block | App name | Modeled on | Stage |
| --- | --- | --- | --- |
| `stereoChorus` | CE-2 Chorus | Boss CE-2 Chorus | 42 |
| `flanger` | Electric Mistress | Electro-Harmonix Electric Mistress | 43 |
| `phaser` | Phase 90 | MXR Phase 90 | 44 |
| `tremolo` | Tremulator | Demeter Tremulator | 45 |
| `vibrato` | VB-2 Vibrato | Boss VB-2 Vibrato | 46 |

Parameter ranges:

- CE-2 Chorus: Rate, Depth, Delay, Feedback, Width, Tone, Mix, Sync.
- Electric Mistress: Rate, Depth, Manual, Feedback, HPF, LPF, Mix, Sync.
- Phase 90: Rate, Depth, Stages, Feedback, Center Frequency, Stereo Width, Mix, Sync.
- Tremulator: Rate, Depth, Waveform, Symmetry, Stereo Phase, Level, Sync.
- VB-2 Vibrato: Rate, Pitch Depth, Waveform, Stereo Width, Tone, Mix, Sync.

Every control changes the rendered output. The host test `tc_modulation_test`
covers controls 328-365, checks that each one changes the sound, checks that
every model produces a different response, and checks that every control ID is
tested.