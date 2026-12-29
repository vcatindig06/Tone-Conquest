# Tone Conquest FX, Amp, and Cab Parameter Reference

This file lists every effect block, amp model, and cabinet model in the app,
except the NAM capture block. Blocks are grouped by category and each
parameter is listed with its ID, control type, range, and display unit.

## Conventions

- Every parameter is stored as a normalized value from `0` to `100`.
- "Knob" means a continuous control from `0` to `100` unless another range is
  shown.
- "Switch" means an Off/On control: `0` = Off, `100` = On.
- "Dropdown" means a fixed list of choices.
- The display value in the app is shown in the "Range / format" column.
- Each native block also has a block bypass (power) switch. This is separate
  from the parameters.
- NAM capture parameters (`394`-`400`) are not covered here.
- Orange cabinet parameters (`401`-`413`) are stored in the engine, but the
  app currently ignores edits for IDs of `401` and above.

Choice lists used by several blocks:

- Sync Note: `0` = 1/16, `10` = 1/8D, `20` = 1/8, `35` = 1/4D, `50` = 1/4,
  `75` = 1/2, `100` = 1/1.
- Waveform: `0` = Sine, `50` = Triangle, `100` = Square.

## Dynamics

### Decimator Gate (`gate`, stage 1)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 1 | Threshold | Knob | -80.0 to 0.0 dBFS |
| 85 | Attack | Knob | 0.1 to 100.0 ms |
| 86 | Hold | Knob | 0 to 500 ms |
| 87 | Release | Knob | 5 to 1000 ms |
| 88 | Depth | Knob | 0.0 to 80.0 dB |

### NS-2 Gate (`gate_utility`, stage 14)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 66 | Threshold | Knob | -80.0 to 0.0 dBFS |
| 67 | Attack | Knob | 0.1 to 100.0 ms |
| 68 | Decay | Knob | 1 to 500 ms |
| 69 | Release | Knob | 5 to 1000 ms |
| 70 | Floor | Knob | -80.0 to 0.0 dB |
| 71 | Softness | Knob | 2.0 to 20.0 dB |

### Sentry Gate (`gate_adaptive`, stage 15)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 73 | Sensitivity | Knob | 0 to 100 % |
| 77 | Noise Learn | Switch | Off / On |
| 74 | Adapt Speed | Knob | 10 to 2000 ms |
| 72 | Threshold | Knob | -80.0 to 0.0 dBFS |
| 75 | Hold | Knob | 0 to 500 ms |
| 76 | Release | Knob | 5 to 1500 ms |

### Zuul Gate (`gate_sidechain`, stage 16)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 78 | Threshold | Knob | -80.0 to 0.0 dBFS |
| 79 | Sidechain Source | Dropdown | Input (`0`) / External (`50`) / Internal (`100`) |
| 80 | Detector | Dropdown | Peak (`0`) / RMS (`50`) |
| 81 | Sidechain Filter | Knob | 20 to 20000 Hz (log) |
| 82 | Attack | Knob | 0.1 to 100.0 ms |
| 83 | Release | Knob | 5 to 1000 ms |

### Diamond Comp (`compressor`, stage 2)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 2 | Sensitivity | Knob | 0 to 100 % |
| 3 | Recovery | Knob | 80 to 1200 ms |
| 4 | Memory | Knob | 0 to 100 % |
| 5 | HPF | Knob | 20 to 250 Hz |
| 6 | Output Trim | Knob | -12.0 to +12.0 dB |
| 7 | Parallel | Knob | 0 to 100 % |

### Dyna Comp (`compressor_vintage`, stage 3)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 34 | Sustain | Knob | 0 to 100 % |
| 35 | Pick Attack | Knob | 0 to 100 % |
| 36 | Tone | Knob | 0 to 100 % |
| 37 | Color | Knob | 0 to 100 % |
| 38 | Level | Knob | -12.0 to +12.0 dB |
| 39 | Blend | Knob | 0 to 100 % |

### Empress Comp (`compressor_studio`, stage 7)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 40 | Threshold | Knob | -36.0 to 0.0 dBFS |
| 41 | Ratio | Knob | 1.5 to 10.0 :1 |
| 42 | Attack | Knob | 0.1 to 100.0 ms |
| 43 | Release | Knob | 10 to 1000 ms |
| 44 | Knee | Knob | 0.0 to 18.0 dB |
| 45 | Makeup Gain | Knob | -12.0 to +18.0 dB |
| 84 | Sidechain HPF | Knob | Off below 1, else 20 to 500 Hz |

### M76 Comp (`compressor_vca`, stage 11)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 46 | Clamp | Knob | 0 to 100 % |
| 47 | Punch | Knob | 0.1 to 50.0 ms |
| 48 | Snap | Knob | 10 to 500 ms |
| 49 | Max Reduction | Knob | 0.0 to 24.0 dB |
| 50 | Detector HPF | Knob | Off below 1, else 20 to 300 Hz |
| 51 | Output | Knob | -12.0 to +12.0 dB |

### PC-2A Comp (`compressor_tube`, stage 12)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 52 | Input Drive | Knob | 0.0 to 24.0 dB |
| 53 | Bias | Knob | -50 to +50 % |
| 54 | Density | Knob | 0 to 100 % |
| 55 | Bloom | Knob | 50 to 1500 ms |
| 56 | Harmonics | Knob | 0 to 100 % |
| 57 | Output | Knob | -18.0 to +12.0 dB |

### Atlas Comp (`compressor_digital`, stage 13)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 58 | Reduction | Knob | 0.0 to 18.0 dB |
| 59 | Response | Knob | 0.1 to 100.0 ms |
| 60 | Return | Knob | 5 to 2000 ms |
| 61 | Ahead | Knob | 0.0 to 10.0 ms |
| 62 | Hold | Knob | 0 to 500 ms |
| 63 | Detector | Dropdown | Peak (`0`) / RMS (`50`) / Hybrid (`100`) |
| 64 | Transient Keep | Knob | 0 to 100 % |
| 65 | Output Guard | Dropdown | Off (`0`) / -0.3 (`25`) / -1 (`50`) / -3 dBFS (`100`) |

## Amp

### Twin Reverb (`amp`, stage 5)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 11 | Gain | Knob | 0 to 100 % |
| 12 | Bass | Knob | 0 to 100 % |
| 13 | Mid | Knob | 0 to 100 % |
| 14 | Treble | Knob | 0 to 100 % |
| 15 | Presence | Knob | 0 to 100 % |
| 89 | Bright | Switch | Off / On |
| 16 | Master | Knob | 0 to 100 % |

### Matchless DC-30 (`amp_edge`, stage 17)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 11 | Gain | Knob | 0 to 100 % |
| 12 | Bass | Knob | 0 to 100 % |
| 13 | Mid | Knob | 0 to 100 % |
| 14 | Treble | Knob | 0 to 100 % |
| 15 | Presence | Knob | 0 to 100 % |
| 90 | Sag | Knob | 0 to 100 % |
| 91 | Breakup | Knob | 0 to 100 % |
| 16 | Master | Knob | 0 to 100 % |

### AC30 OD (`amp_overdrive`, stage 18)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 11 | Gain | Knob | 0 to 100 % |
| 12 | Bass | Knob | 0 to 100 % |
| 13 | Mid | Knob | 0 to 100 % |
| 14 | Treble | Knob | 0 to 100 % |
| 15 | Presence | Knob | 0 to 100 % |
| 92 | Resonance | Knob | 0 to 100 % |
| 93 | Tight | Knob | 0 to 100 % |
| 16 | Master | Knob | 0 to 100 % |

### SLO-100 Lead (`amp_lead`, stage 19)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 11 | Gain | Knob | 0 to 100 % |
| 12 | Bass | Knob | 0 to 100 % |
| 13 | Mid | Knob | 0 to 100 % |
| 14 | Treble | Knob | 0 to 100 % |
| 15 | Presence | Knob | 0 to 100 % |
| 92 | Resonance | Knob | 0 to 100 % |
| 94 | Lead Boost | Knob | 0 to 100 % |
| 16 | Master | Knob | 0 to 100 % |

## Cab

All cabinets share the same controls:

- HPF: high-pass filter, 20 to 500 Hz.
- LPF: low-pass filter, 2000 to 20000 Hz.
- Room: room mix, 0 to 100 %.
- Output: output level, 0 to 100 %.
- Mic 1 and Mic 2: Position (0 to 100 %), Proximity (0 to 100 %),
  Level (0 to 100 %), and Pan (0 to 100 %).
- The Mic page also has a Mic Type selector (Shure SM57, Royer R-121,
  AKG C414). The Mic Type is not a DSP parameter. It is stored per preset
  in the optional `cabMicTypes` map, keyed by cab block ID with
  `[Mic 1 type, Mic 2 type]` values: 0 = Shure SM57, 1 = Royer R-121,
  2 = AKG C414. Example: `"cabMicTypes": {"cab_american": [1, 0]}`.

### Vox AC30 2x12 (`cab_chime`, stage 20)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 95 | HPF | Knob | 20 to 500 Hz |
| 96 | LPF | Knob | 2000 to 20000 Hz |
| 99 | Room | Knob | 0 to 100 % |
| 17 | Output | Knob | 0 to 100 % |
| 100 | Mic1 Position | Mic knob | 0 to 100 % |
| 101 | Mic1 Proximity | Mic knob | 0 to 100 % |
| 102 | Mic1 Level | Mic knob | 0 to 100 % |
| 103 | Mic1 Pan | Mic knob | 0 to 100 % |
| 104 | Mic2 Position | Mic knob | 0 to 100 % |
| 105 | Mic2 Proximity | Mic knob | 0 to 100 % |
| 106 | Mic2 Level | Mic knob | 0 to 100 % |
| 107 | Mic2 Pan | Mic knob | 0 to 100 % |

### Fender Deluxe 1x12 (`cab_american`, stage 21)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 108 | HPF | Knob | 20 to 500 Hz |
| 109 | LPF | Knob | 2000 to 20000 Hz |
| 112 | Room | Knob | 0 to 100 % |
| 17 | Output | Knob | 0 to 100 % |
| 113 | Mic1 Position | Mic knob | 0 to 100 % |
| 114 | Mic1 Proximity | Mic knob | 0 to 100 % |
| 115 | Mic1 Level | Mic knob | 0 to 100 % |
| 116 | Mic1 Pan | Mic knob | 0 to 100 % |
| 117 | Mic2 Position | Mic knob | 0 to 100 % |
| 118 | Mic2 Proximity | Mic knob | 0 to 100 % |
| 119 | Mic2 Level | Mic knob | 0 to 100 % |
| 120 | Mic2 Pan | Mic knob | 0 to 100 % |

### Marshall 1960 4x12 (`cab_british`, stage 22)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 121 | HPF | Knob | 20 to 500 Hz |
| 122 | LPF | Knob | 2000 to 20000 Hz |
| 125 | Room | Knob | 0 to 100 % |
| 17 | Output | Knob | 0 to 100 % |
| 126 | Mic1 Position | Mic knob | 0 to 100 % |
| 127 | Mic1 Proximity | Mic knob | 0 to 100 % |
| 128 | Mic1 Level | Mic knob | 0 to 100 % |
| 129 | Mic1 Pan | Mic knob | 0 to 100 % |
| 130 | Mic2 Position | Mic knob | 0 to 100 % |
| 131 | Mic2 Proximity | Mic knob | 0 to 100 % |
| 132 | Mic2 Level | Mic knob | 0 to 100 % |
| 133 | Mic2 Pan | Mic knob | 0 to 100 % |

### Orange PPC212V 2x12 (`cab_orange`, stage 67)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 401 | HPF | Knob (engine only) | 20 to 500 Hz |
| 402 | LPF | Knob (engine only) | 2000 to 20000 Hz |
| 403 | Colour | Engine only, not shown | 0 to 100 % |
| 404 | Speaker Edge | Engine only, not shown | 0 to 100 % |
| 405 | Room | Knob (engine only) | 0 to 100 % |
| 17 | Output | Knob | 0 to 100 % |
| 406 | Mic1 Position | Mic knob | 0 to 100 % |
| 407 | Mic1 Proximity | Mic knob | 0 to 100 % |
| 408 | Mic1 Level | Mic knob | 0 to 100 % |
| 409 | Mic1 Pan | Mic knob | 0 to 100 % |
| 410 | Mic2 Position | Mic knob | 0 to 100 % |
| 411 | Mic2 Proximity | Mic knob | 0 to 100 % |
| 412 | Mic2 Level | Mic knob | 0 to 100 % |
| 413 | Mic2 Pan | Mic knob | 0 to 100 % |

## Drive

### TS808 Drive (`drive`, stage 4)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 8 | Drive | Knob | 0 to 100 % |
| 9 | Tone | Knob | 0 to 100 % |
| 10 | Level | Knob | 0 to 100 % |
| 134 | Mid Push | Knob | 0 to 100 % |

### Klon Centaur (`drive_gold`, stage 23)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 135 | Gain | Knob | 0 to 100 % |
| 136 | Treble | Knob | 0 to 100 % |
| 137 | Output | Knob | 0 to 100 % |
| 138 | Clean Blend | Knob | 0 to 100 % |
| 139 | Headroom | Knob | 0 to 100 % |

### Timmy Overdrive (`drive_timmy`, stage 24)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 140 | Drive | Knob | 0 to 100 % |
| 141 | Tone | Knob | 0 to 100 % |
| 142 | Presence | Knob | 0 to 100 % |
| 143 | Clipping | Dropdown | Soft (`0`) / Hard (`50`) / Asymmetric (`100`) |
| 144 | Level | Knob | 0 to 100 % |

### RAT Distortion (`drive_rat`, stage 25)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 145 | Distortion | Knob | 0 to 100 % |
| 146 | Filter | Knob | 0 to 100 % |
| 147 | Volume | Knob | 0 to 100 % |
| 148 | Clipping | Dropdown | Silicon (`0`) / LED (`100`) |

### Fuzz Face (`drive_vintage_fuzz`, stage 26)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 149 | Fuzz | Knob | 0 to 100 % |
| 150 | Tone | Knob | 0 to 100 % |
| 151 | Volume | Knob | 0 to 100 % |
| 152 | Bias | Knob | 0 to 100 % |
| 153 | Cleanup | Knob | 0 to 100 % |

### Big Muff (`drive_sustain_fuzz`, stage 27)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 154 | Sustain | Knob | 0 to 100 % |
| 155 | Tone | Knob | 0 to 100 % |
| 156 | Compression | Knob | 0 to 100 % |
| 157 | Texture | Knob | 0 to 100 % |
| 158 | Level | Knob | 0 to 100 % |

### RC Booster (`drive_clean_booster`, stage 28)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 159 | Boost | Knob | 0 to 100 % |
| 160 | Bass | Knob | 0 to 100 % |
| 161 | Treble | Knob | 0 to 100 % |
| 162 | Headroom | Knob | 0 to 100 % |
| 163 | Output | Knob | 0 to 100 % |

## EQ

### Source Audio EQ2 (`eq_parametric`, stage 8)

Eight bands, each with Type, Freq, Gain, Q, and Bypass, plus an Output knob.

- Type: dropdown Peak / Low Shelf / High Shelf / LPF.
- Freq: 20 Hz to 20 kHz (log scale; shows Hz below 1 kHz and kHz above).
- Gain: -12.0 to +12.0 dB.
- Q: 0.10 to 1.09.
- Bypass: dropdown Active / Bypassed.
- Output: 0 to 100 %.

| Band | Type ID | Freq ID | Gain ID | Q ID | Bypass ID |
| --- | --- | --- | --- | --- | --- |
| 1 | 164 | 165 | 166 | 167 | 168 |
| 2 | 169 | 170 | 171 | 172 | 173 |
| 3 | 174 | 175 | 176 | 177 | 178 |
| 4 | 179 | 180 | 181 | 182 | 183 |
| 5 | 184 | 185 | 186 | 187 | 188 |
| 6 | 189 | 190 | 191 | 192 | 193 |
| 7 | 194 | 195 | 196 | 197 | 198 |
| 8 | 199 | 200 | 201 | 202 | 203 |

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 204 | Output | Knob | 0 to 100 % |

### M-EQ Driver (`eq_dynamic`, stage 29)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 205 | Frequency | Knob | 0 to 100 % |
| 206 | Gain | Knob | 0 to 100 % |
| 207 | Q | Knob | 0 to 100 % |
| 208 | Threshold | Knob | 0 to 100 % |
| 209 | Dynamic Range | Knob | 0 to 100 % |
| 210 | Attack | Knob | 0 to 100 % |
| 211 | Release | Knob | 0 to 100 % |
| 212 | Output | Knob | 0 to 100 % |

### Enieqma (`eq_tonestack`, stage 30)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 213 | Bass | Knob | 0 to 100 % |
| 214 | Mid | Knob | 0 to 100 % |
| 215 | Treble | Knob | 0 to 100 % |
| 216 | Presence | Knob | 0 to 100 % |
| 217 | Depth | Knob | 0 to 100 % |
| 218 | Output | Knob | 0 to 100 % |

### EQDELUXE (`eq_vintage`, stage 31)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 219 | Low Frequency | Knob | 0 to 100 % |
| 220 | Low Boost | Knob | 0 to 100 % |
| 221 | Low Attenuation | Knob | 0 to 100 % |
| 222 | High Frequency | Knob | 0 to 100 % |
| 223 | High Boost | Knob | 0 to 100 % |
| 224 | Bandwidth | Knob | 0 to 100 % |
| 225 | Output | Knob | 0 to 100 % |

## Delay

### DD-8 Digital (`delay`, stage 9)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 273 | Mix | Knob | 0 to 100 % |
| 274 | Feedback | Knob | 0 to 100 % |
| 275 | High Pass | Knob | 0 to 100 % |
| 276 | Low Pass | Knob | 0 to 100 % |
| 277 | Sync | Switch | Off / On |
| 278 | Sync Note | Dropdown | Sync Note list |
| 279 | Delay Time | Knob | 0 to 100 % |
| 280 | Mod Rate | Knob | 0 to 100 % |
| 281 | Mod Depth | Knob | 0 to 100 % |
| 282 | Drive | Knob | 0 to 100 % |
| 283 | Trails | Knob | 0 to 100 % |

### Carbon Copy (`delay_warm`, stage 38)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 284 | Mix | Knob | 0 to 100 % |
| 285 | Feedback | Knob | 0 to 100 % |
| 286 | Delay Time | Knob | 0 to 100 % |
| 287 | Sync | Switch | Off / On |
| 288 | Sync Note | Dropdown | Sync Note list |
| 289 | High Pass | Knob | 0 to 100 % |
| 290 | Low Pass | Knob | 0 to 100 % |
| 291 | Mod Rate | Knob | 0 to 100 % |
| 292 | Mod Depth | Knob | 0 to 100 % |
| 293 | Drive | Knob | 0 to 100 % |
| 294 | Width | Knob | 0 to 100 % |
| 295 | Trails | Switch | Off / On |

### Space Echo (`delay_tape`, stage 39)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 296 | Mix | Knob | 0 to 100 % |
| 297 | Feedback | Knob | 0 to 100 % |
| 298 | Delay Time | Knob | 0 to 100 % |
| 299 | Sync | Switch | Off / On |
| 300 | Sync Note | Dropdown | Sync Note list |
| 301 | High Pass | Knob | 0 to 100 % |
| 302 | Low Pass | Knob | 0 to 100 % |
| 303 | Mod Rate | Knob | 0 to 100 % |
| 304 | Mod Depth | Knob | 0 to 100 % |
| 305 | Drive | Knob | 0 to 100 % |
| 306 | Trails | Switch | Off / On |

### Giga Delay (`delay_dual`, stage 40)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 307 | Mix | Knob | 0 to 100 % |
| 308 | Delay Time L | Knob | 0 to 100 % |
| 309 | Delay Time R | Knob | 0 to 100 % |
| 310 | Sync L | Switch | Off / On |
| 311 | Sync R | Switch | Off / On |
| 312 | Sync Note | Dropdown | Sync Note list |
| 313 | Feedback L | Knob | 0 to 100 % |
| 314 | Feedback R | Knob | 0 to 100 % |
| 315 | X-Feedback | Knob | 0 to 100 % |
| 316 | Link Feedback | Switch | Off / On |
| 317 | High Pass | Knob | 0 to 100 % |
| 318 | Low Pass | Knob | 0 to 100 % |
| 319 | Trails | Switch | Off / On |

### Belle Epoch (`delay_slap`, stage 41)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 320 | Mix | Knob | 0 to 100 % |
| 321 | Delay Time | Knob | 0 to 100 % |
| 322 | Feedback | Knob | 0 to 100 % |
| 323 | High Pass | Knob | 0 to 100 % |
| 324 | Low Pass | Knob | 0 to 100 % |
| 325 | Drive | Knob | 0 to 100 % |
| 326 | Width | Knob | 0 to 100 % |
| 327 | Trails | Switch | Off / On |

## Reverb

### BigSky Hall (`reverb_hall`, stage 32)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 226 | Decay | Knob | 0 to 100 % |
| 227 | Pre-Delay | Knob | 0 to 100 % |
| 228 | Size | Knob | 0 to 100 % |
| 229 | Damping | Knob | 0 to 100 % |
| 230 | Diffusion | Knob | 0 to 100 % |
| 231 | Stereo Width | Knob | 0 to 100 % |
| 232 | Mix | Knob | 0 to 100 % |

### Empress Plate (`reverb_plate`, stage 33)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 233 | Decay | Knob | 0 to 100 % |
| 234 | Pre-Delay | Knob | 0 to 100 % |
| 235 | Damping | Knob | 0 to 100 % |
| 236 | Diffusion | Knob | 0 to 100 % |
| 237 | Modulation | Knob | 0 to 100 % |
| 238 | Metal | Knob | 0 to 100 % |
| 239 | Stereo Width | Knob | 0 to 100 % |
| 240 | Mix | Knob | 0 to 100 % |

### FRV-1 Spring (`reverb_spring`, stage 34)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 241 | Dwell | Knob | 0 to 100 % |
| 242 | Decay | Knob | 0 to 100 % |
| 243 | Drip | Knob | 0 to 100 % |
| 244 | Tone | Knob | 0 to 100 % |
| 245 | Spring Resonance | Knob | 0 to 100 % |
| 246 | Stereo Width | Knob | 0 to 100 % |
| 247 | Mix | Knob | 0 to 100 % |

### Astral Shimmer (`reverb_shimmer`, stage 35)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 248 | Decay | Knob | 0 to 100 % |
| 249 | Pre-Delay | Knob | 0 to 100 % |
| 250 | Pitch Shift | Dropdown | +12 (`0`) / +24 (`100`) |
| 251 | Shimmer Level | Knob | 0 to 100 % |
| 252 | Tone | Knob | 0 to 100 % |
| 253 | Diffusion | Knob | 0 to 100 % |
| 254 | Stereo Width | Knob | 0 to 100 % |
| 255 | Mix | Knob | 0 to 100 % |

### Cloudburst (`reverb_cloud`, stage 36)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 256 | Decay | Knob | 0 to 100 % |
| 257 | Density | Knob | 0 to 100 % |
| 258 | Diffusion | Knob | 0 to 100 % |
| 259 | Modulation Depth | Knob | 0 to 100 % |
| 260 | HPF | Knob | 0 to 100 % |
| 261 | LPF | Knob | 0 to 100 % |
| 262 | Freeze | Switch | Off / On |
| 263 | Mix | Knob | 0 to 100 % |

### BigSky Bloom (`reverb_bloom`, stage 37)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 264 | Bloom Time | Knob | 0 to 100 % |
| 265 | Decay | Knob | 0 to 100 % |
| 266 | Pre-Delay | Knob | 0 to 100 % |
| 267 | Bloom Amount | Knob | 0 to 100 % |
| 268 | Diffusion | Knob | 0 to 100 % |
| 269 | Modulation Depth | Knob | 0 to 100 % |
| 270 | Tone | Knob | 0 to 100 % |
| 271 | Stereo Width | Knob | 0 to 100 % |
| 272 | Mix | Knob | 0 to 100 % |

## Modulation

### CE-2 Chorus (`mod_chorus`, stage 42)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 328 | Rate | Knob | 0 to 100 % |
| 329 | Depth | Knob | 0 to 100 % |
| 330 | Delay | Knob | 0 to 100 % |
| 331 | Feedback | Knob | 0 to 100 % |
| 332 | Width | Knob | 0 to 100 % |
| 333 | Tone | Knob | 0 to 100 % |
| 334 | Mix | Knob | 0 to 100 % |
| 335 | Sync | Switch | Off / On |

### Electric Mistress (`mod_flanger`, stage 43)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 336 | Rate | Knob | 0 to 100 % |
| 337 | Depth | Knob | 0 to 100 % |
| 338 | Manual | Knob | 0 to 100 % |
| 339 | Feedback | Knob | 0 to 100 % |
| 340 | HPF | Knob | 0 to 100 % |
| 341 | LPF | Knob | 0 to 100 % |
| 342 | Mix | Knob | 0 to 100 % |
| 343 | Sync | Switch | Off / On |

### Phase 90 (`mod_phaser`, stage 44)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 344 | Rate | Knob | 0 to 100 % |
| 345 | Depth | Knob | 0 to 100 % |
| 346 | Stages | Dropdown | 2 (`0`) / 4 (`20`) / 6 (`40`) / 8 (`60`) / 10 (`80`) / 12 (`100`) |
| 347 | Feedback | Knob | 0 to 100 % |
| 348 | Center Frequency | Knob | 0 to 100 % |
| 349 | Stereo Width | Knob | 0 to 100 % |
| 350 | Mix | Knob | 0 to 100 % |
| 351 | Sync | Switch | Off / On |

### Tremulator (`mod_tremolo`, stage 45)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 352 | Rate | Knob | 0 to 100 % |
| 353 | Depth | Knob | 0 to 100 % |
| 354 | Waveform | Dropdown | Waveform list |
| 355 | Symmetry | Knob | 0 to 100 % |
| 356 | Stereo Phase | Knob | 0 to 100 % |
| 357 | Level | Knob | 0 to 100 % |
| 358 | Sync | Switch | Off / On |

### VB-2 Vibrato (`mod_vibrato`, stage 46)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 359 | Rate | Knob | 0 to 100 % |
| 360 | Pitch Depth | Knob | 0 to 100 % |
| 361 | Waveform | Dropdown | Waveform list |
| 362 | Stereo Width | Knob | 0 to 100 % |
| 363 | Tone | Knob | 0 to 100 % |
| 364 | Mix | Knob | 0 to 100 % |
| 365 | Sync | Switch | Off / On |

## Pitch

### OC-2 Octaver (`pitch_octave`, stage 47)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 366 | Dry | Knob | 0 to 100 % |
| 367 | Sub Octave | Knob | 0 to 100 % |
| 368 | Octave Up | Knob | 0 to 100 % |
| 369 | Octave -2 | Knob | 0 to 100 % |
| 370 | Tone | Knob | 0 to 100 % |

### PS-6 Harmonist (`pitch_chromatic`, stage 48)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 371 | Pitch | Knob | 0 to 100 % |
| 372 | Fine Tune | Knob | 0 to 100 % |
| 373 | Mode | Dropdown | Mono (`0`) / Poly (`100`) |
| 374 | Mix | Knob | 0 to 100 % |
| 375 | Level | Knob | 0 to 100 % |

### Whammy (`pitch_expression`, stage 49)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 376 | Heel Pitch | Knob | 0 to 100 % |
| 377 | Toe Pitch | Knob | 0 to 100 % |
| 378 | Pedal Position | Knob | 0 to 100 % |
| 379 | Mix | Knob | 0 to 100 % |
| 380 | Level | Knob | 0 to 100 % |
| 381 | Pedal Curve | Dropdown | Linear (`0`) / Logarithmic (`100`) |

## Utility

### Volume (`volume`, stage 61)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 382 | Volume | Knob | 0 to 100 % |

### Gain (`gain`, stage 62)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 383 | Level | Knob | 0 to 100 % |

### Phase Doctor (`phase_doctor`, stage 63)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 384 | Phase Alignment | Switch | Off / On |
| 385 | Additional Phase Adjustment | Switch | Off / On |

### Blend (`blend`, stage 64)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 386 | Source | Dropdown | Input (`0`) / Grid (`100`) |
| 387 | Blend | Knob | 0 to 100 % |
| 388 | Blend Level | Knob | 0 to 100 % |
| 389 | Output | Knob | 0 to 100 % |

### Doubler (`doubler`, stage 65)

| ID | Parameter | Control | Range / format |
| --- | --- | --- | --- |
| 390 | Source / Trigger | Dropdown | Off (`0`) / Grid (`100`) |
| 391 | Input | Dropdown | Left (`0`) / Stereo (`50`) / Right (`100`) |
| 392 | Spread | Knob | 0 to 100 % |
| 393 | Level | Knob | 0 to 100 % |

## Routing (internal)

These blocks are kept for saved-preset compatibility and chain slot
alignment. They are not in the FX chooser.

- `input` (legacy): ID `0` Gain, -24.0 to +24.0 dB.
- `input_1` / `input_2`: IDs `0` Gain (dB), `382`, `383`, `384`.
- `output_1` / `output_2`: IDs `382`, `385`, `386`, `387`.
