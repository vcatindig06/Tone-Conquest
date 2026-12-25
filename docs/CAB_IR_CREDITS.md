# Cabinet impulse response credits

The four named cabinet blocks use embedded measured impulse responses.

## Vox, Fender and Marshall

Source: **CabImpulse** (https://github.com/DCisHurt/CabImpulse) by Roger Chen,
licensed under the MIT License
(https://github.com/DCisHurt/CabImpulse/blob/master/LICENSE).

Credit: **IR: CabImpulse by Roger Chen**

| Engine block | Cabinet | Source response | Kind |
| --- | --- | --- | --- |
| `chimeCab` (stage 20) | Vox AC30 2x12 | `IR_48000_Top_Boost_57_Mid.wav` | Measured: SM57, mid position, on-axis, 48 kHz 24-bit mono |
| `americanCab` (stage 21) | Fender Deluxe 1x12 | `IR_48000_Tweed_57_Mid.wav` | Measured: SM57, mid position, on-axis, 48 kHz 24-bit mono |
| `britishCab` (stage 22) | Marshall 1960 4x12 | `IR_48000_1960_57_Mid.wav` | Measured: SM57, mid position, on-axis, 48 kHz 24-bit mono |

## Orange

Source: **Darwin's Cat** (https://darwinscat.com), Orange PPC212V pack,
`04-event-horizon.wav`, licensed under CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/).

Credit: **IR: Darwin's Cat, darwinscat.com**

| Engine block | Cabinet | Source response | Kind |
| --- | --- | --- | --- |
| `orangeCab` (stage 67) | Orange PPC212V 2x12 | Orange PPC212V pack, `04-event-horizon.wav` | Measured from a real PPC212V cabinet |

## Changes

The source 48 kHz, 24-bit mono WAV files are converted to 16-bit PCM and
embedded in `engine/src/dsp/cab_irs.h`.
