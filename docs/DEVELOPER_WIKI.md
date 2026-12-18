# Developer Wiki

## Architecture

- `app/lib/presets.dart` holds the tone controller, preset model, and parameter defaults.
- `app/lib/rig_workspace.dart` holds the full-width rig workspace, on-demand FX chooser, preset/scene/stomp state, and parameter panels.
- `app/lib/routing_stage.dart` draws the signal lanes and branch paths, preset/scene/stomp toolbar, hover feedback, and drag/drop targets.
- `engine/src/dsp/chain.*` holds the DSP chain and block processing.
- `engine/src/tools/audio_tools.h` holds the input-side guitar tuner and post-rig metronome.

## Key concepts

- `nativeBlockOrder` maps UI block ids to engine block indices.
- `chainLayout` stores the 32 slot ids for the 4x8 grid.
- `engineChainOrder()` converts the UI layout to engine order.
- The tuner observes the chosen input before the DSP chain; the metronome is mixed after the chain and does not traverse the rig.
- The FX catalog opens from the routing toolbar or an empty slot; it is not permanently docked beside the signal chain.
- Scene bank indicators show saved snapshots; stomp aliases `cab` and `eq` resolve to all matching Cab and EQ blocks.

## Common tasks

### Add a new FX block

1. Add a `_RigBlock` in `rig_workspace.dart`.
2. Add it to `_fxCatalog`.
3. Add its native stage and parameters in `presets.dart` and the engine.

### Change the grid size

1. Update `_chain` length and `defaultChainLayout`.
2. Update `_StageLayout` centers and build loops in `routing_stage.dart`.

### Run checks

```sh
cd app && flutter analyze --no-fatal-infos && flutter test
cd engine && cmake --build build/host && build/host/tc_routing_test && build/host/tc_tools_test
```