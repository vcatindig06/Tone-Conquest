# Latency Loopback Check

The loopback check turns the release latency targets into measured numbers. It
plays one short chirp from the interface output, captures it on an interface
input, and reports the round-trip delay in milliseconds.

## Targets

| Input source | 128 frame request | 256 frame request |
| --- | --- | --- |
| USB audio interface | under 15 ms | under 25 ms |
| Phone or built-in input | under 30 ms | under 30 ms |

The device may not offer an exact 128 or 256 frame buffer. The result CSV
records both the requested and actual frame counts, and the app picks the
closest buffer size the device offers.

## Setup

1. Connect the USB audio interface to the phone or computer.
2. Wire one interface output back to one interface input with a loopback cable.
3. Set the interface input gain so the signal is strong but not clipping.
4. Close other apps that use the audio device.

## Run on Android

1. Connect the phone over ADB and allow USB debugging.
2. Run the script from the repository root:

```sh
./tools/loopback_check.sh
```

The script grants the record permission, runs
`app.toneconquest.LatencyLoopbackDeviceTest`, and copies the CSV to
`docs/loopback_results/`. The test repeats each frame size five times and
records the median.

If the phone has no input or the loopback signal is missing, the test is
skipped. Check the cable, the input gain, and the selected input device.

The test writes these columns:

`device,android,interface,input_source,requested_frames,actual_frames,sample_rate_hz,latency_ms,target_ms,pass,timestamp`

## Run on a desktop host

Build the host engine, then run:

```sh
build/host/tc_loopback_check --device "my desktop"
```

Use `--runs N` to change the repeat count. The tool prints one CSV row per
frame request. On Linux the host build disables ALSA, so use the Android test
for phone measurements.

## Record results per phone

Save the CSV files for each phone under `docs/loopback_results/`. Use the
records to fill the summary table in
[`loopback_results/README.md`](loopback_results/README.md). Do not copy a
nominal buffer-size value into the table: enter only measured results.

## Manual checks

- [ ] Loopback cable is connected from one output to one input.
- [ ] Run the check at 128 frames and record the actual frame count.
- [ ] Run the check at 256 frames and record the actual frame count.
- [ ] Confirm the measured value is under the target, or note the failure.
- [ ] Repeat on each phone and interface pair.
