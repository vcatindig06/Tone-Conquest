# Amp models

The built-in amp blocks use original DSP models written in code. Each one
follows the behaviour of a real-world amp: its gain stages, clipping and tone
controls. They are not official captures or endorsed by the amp makers. Tone
Conquest is not affiliated with any amp maker named in its model metadata.

| Block id | Stage | Real-world amp | Key controls and behaviour |
| --- | --- | --- | --- |
| `amp` | 5 | Fender Twin Reverb | Gain, Bass, Mid, Treble, Presence, Bright, Master. High-headroom clean tube stage, scooped Fender tone stack and a bright switch that lifts treble and presence. Also the fallback when a NAM model will not load. |
| `amp_edge` | 17 | Matchless DC-30 | Gain, Bass, Mid, Treble, Presence, Sag, Breakup, Master. EL84 asymmetric clipping, chimey top end and a dynamic power-supply sag compressor. |
| `amp_overdrive` | 18 | Vox AC30 | Gain, Bass, Mid, Treble, Presence, Resonance, Tight, Master. Top Boost-style tight low-end cut, mid-focused resonance and asymmetrical EL84 clipping. |
| `amp_lead` | 19 | Soldano SLO-100 | Gain, Bass, Mid, Treble, Presence, Resonance, Lead Boost, Master. Cascaded high-gain stages, asymmetric cold clipping, mid-focused resonance and an output lead boost. |

The host test `engine/tests/amp_cab_test.cpp` checks every control on every
amp block. Each control must change the rendered output, tone controls must
move their band in the expected direction, Master and Lead Boost must raise the
RMS level, and the four amp models must differ from each other.
