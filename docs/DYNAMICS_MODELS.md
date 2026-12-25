# Compressor and gate pedal models

The compressor and gate blocks use original DSP models written in code. Each
one follows the circuit behaviour of a real-world pedal: its gain, detector,
clipping and time controls. They are not official captures or endorsed by the
pedal makers. Tone Conquest is not affiliated with any pedal maker named in its
model metadata.

| Block id | Stage | Real-world pedal | Key controls and behaviour |
| --- | --- | --- | --- |
| `gate` | 1 | ISP Technologies Decimator | Threshold, Attack, Hold, Release, Depth. Threshold opens the gate; Depth sets how far it closes. |
| `compressor` | 2 | Diamond Compressor CPR-1 | Sensitivity, Recovery, Memory, Low-End Reject, Output Trim, Parallel. Optical peak detector with soft knee and detector high-pass. |
| `compressor_vintage` | 3 | MXR Dyna Comp | Sustain, Pick Attack, Tone, Color, Level, Blend. OTA-style sustain with RMS detector, saturation colour and tone roll-off. |
| `compressor_studio` | 7 | Empress Effects Compressor MkII | Threshold, Ratio, Attack, Release, Knee, Makeup Gain, Sidechain HPF. Linked stereo RMS detector with one gain cell. |
| `compressor_vca` | 11 | MXR M76 Studio Compressor | Clamp, Punch, Snap, Max Reduction, Detector HPF, Output. Fast peak VCA detector with a reduction ceiling. |
| `compressor_tube` | 12 | Effectrode PC-2A Tube Compressor | Input Drive, Bias, Density, Bloom, Harmonics, Output. Variable-ratio tube stage with programme-dependent release and harmonics. |
| `compressor_digital` | 13 | Source Audio Atlas Compressor | Reduction, Response, Return, Ahead, Hold, Detector, Transient Keep, Output Guard. Digital lookahead compressor with peak/RMS detector and dry blend. |
| `gate_utility` | 14 | BOSS NS-2 Noise Suppressor | Threshold, Attack, Decay, Release, Floor, Softness. Peak detector with hysteresis and a settable residual floor. |
| `gate_adaptive` | 15 | TC Electronic Sentry Noise Gate | Sensitivity, Noise Learn, Adapt Speed, Threshold, Hold, Release. Slow RMS noise-floor estimate with adaptive threshold margin. |
| `gate_sidechain` | 16 | Fortin Zuul Noise Gate | Threshold, Sidechain Source, Detector, Sidechain Filter, Attack, Release. High-pass key detector tap with a source sensitivity control. |

The host test `engine/tests/dynamics_test.cpp` checks every control on every
compressor and gate block. Each control must change the rendered output, each
output control must raise the RMS level, and every block must differ from the
other blocks.
