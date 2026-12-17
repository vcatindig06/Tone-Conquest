# Developer Wiki

## Architecture

- `app/lib/presets.dart` holds the tone controller, preset model, and parameter defaults.
- `app/lib/rig_workspace.dart` holds the rig grid UI, block catalog, and parameter panels.
- `app/lib/routing_stage.dart` draws the routing canvas and handles drag and drop.
- `engine/src/dsp/chain.*` holds the DSP chain and block processing.

## Key concepts

- `nativeBlockOrder` maps UI block ids to engine block indices.
- `chainLayout` stores the 32 slot ids for the 4x8 grid.
- `engineChainOrder()` converts the UI layout to engine order.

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
cd engine && cmake --build build/host && build/host/tc_routing_test
```