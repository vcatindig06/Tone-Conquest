# Reverb pedal models

The six built-in reverb blocks are modeled on real guitar reverb pedals.
Each model is original DSP code inspired by the pedal. It is not an official
capture, clone, or endorsement of the pedal maker.

| Block | App name | Modeled on | Stage |
| --- | --- | --- | --- |
| `reverbHall` | BigSky Hall | Strymon BigSky Hall | 32 |
| `reverbPlate` | Empress Plate | Empress Effects Reverb Plate | 33 |
| `reverbSpring` | FRV-1 Spring | Boss FRV-1 '63 Fender Reverb | 34 |
| `reverbShimmer` | Astral Shimmer | EarthQuaker Devices Astral Destiny | 35 |
| `reverbCloud` | Cloudburst | Strymon Cloudburst | 36 |
| `reverbBloom` | BigSky Bloom | Strymon BigSky Bloom | 37 |

Parameter ranges:

- Hall: Decay, Pre-Delay, Size, Damping, Diffusion, Stereo Width, Mix.
- Plate: Decay, Pre-Delay, Damping, Diffusion, Modulation, Metal, Stereo Width, Mix.
- Spring: Dwell, Decay, Drip, Tone, Spring Resonance, Stereo Width, Mix.
- Shimmer: Decay, Pre-Delay, Pitch Shift, Shimmer Level, Tone, Diffusion, Stereo Width, Mix.
- Cloud: Decay, Density, Diffusion, Modulation Depth, HPF, LPF, Freeze, Mix.
- Bloom: Bloom Time, Decay, Pre-Delay, Bloom Amount, Diffusion, Modulation Depth, Tone, Stereo Width, Mix.

Every control changes the rendered output. The host test `tc_reverb_test`
covers controls 226-272, checks that each one changes the sound, checks that
every model produces a different response, and checks that every control ID is
tested.