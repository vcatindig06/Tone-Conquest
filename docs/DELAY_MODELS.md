# Delay pedal models

The five built-in delay blocks are modeled on real guitar delay pedals.
Each model is original DSP code inspired by the pedal. It is not an official
capture, clone, or endorsement of the pedal maker. Tone Conquest is not
affiliated with any pedal maker named in its model metadata.

| Block | App name | Modeled on | Stage |
| --- | --- | --- | --- |
| `delay` | DD-8 Digital | Boss DD-8 Digital Delay | 9 |
| `analogDelay` | Carbon Copy | MXR Carbon Copy | 38 |
| `tapeDelay` | Space Echo | Roland RE-201 Space Echo | 39 |
| `dualDelay` | Giga Delay | Boss DD-20 Giga Delay | 40 |
| `slapbackDelay` | Belle Epoch | Catalinbread Belle Epoch | 41 |

Parameter ranges:

- DD-8 Digital: Mix, Feedback, High Pass, Low Pass, Sync, Sync Note, Delay Time, Mod Rate, Mod Depth, Drive, Trails.
- Carbon Copy: Mix, Feedback, Delay Time, Sync, Sync Note, High Pass, Low Pass, Mod Rate, Mod Depth, Drive, Width, Trails.
- Space Echo: Mix, Feedback, Delay Time, Sync, Sync Note, High Pass, Low Pass, Mod Rate, Mod Depth, Drive, Trails.
- Giga Delay: Mix, Delay Time L, Delay Time R, Sync L, Sync R, Sync Note, Feedback L, Feedback R, X-Feedback, Link Feedback, High Pass, Low Pass, Trails.
- Belle Epoch: Mix, Delay Time, Feedback, High Pass, Low Pass, Drive, Width, Trails.

Every control changes the rendered output. The host test `tc_delay_test`
covers controls 273-327, checks that each one changes the sound, checks that
every model produces a different response, and checks that every control ID is
tested.