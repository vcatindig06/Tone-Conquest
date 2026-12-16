# Tone Conquest — FX Grid and Orientation UI Update

Date: 2026-12-16
Branch: `feature/fx-grid-orientation-ui`

## Scope

Make the editable 16-slot FX grid the primary Rig experience. Keep the C++ DSP engine and its existing parameter/control bridge unchanged.

## Implementation checklist

- [x] Replace the permanent side-mounted FX library with an on-demand add-effect sheet.
- [x] Make empty grid slots actionable entry points to the effect catalogue.
- [x] Add adaptive grid sizing: two columns in portrait, four columns in landscape.
- [x] Draw distinct vector glyphs for Dynamics, Amp, Cab, EQ, Drive, Reverb, Delay, Modulation, Pitch and Routing.
- [x] Assign a category accent palette to tiles, add-effect category selectors and block editors.
- [x] Open the selected block's parameter editor from its grid tile.
- [x] Allow removal of native DSP and catalogue-preview blocks.
- [x] Start a new rig with 16 empty FX positions and no selected preset.
- [x] Persist the 16-slot rig layout in preset schema version 9.
- [x] Migrate schema versions 1–8 to their prior default slot arrangement so existing preset files remain readable.
- [x] Default Android startup to portrait; allow portrait/landscape selection in Settings.
- [x] Persist orientation selection in Android app preferences.
- [x] Remove the manifest-level landscape lock.
- [x] Update automated tests for grid, add/remove, gate-family replacement, preset migration and orientation settings.

## Verification checklist

- [ ] `flutter analyze --no-fatal-infos`
- [ ] `flutter test`
- [ ] `flutter build apk --debug`
- [ ] Install on a portrait phone and confirm the grid is the dominant Rig view.
- [ ] Add and remove each native DSP block type; confirm the engine bypass state follows the grid state.
- [ ] Confirm catalogue-only blocks are clearly marked as preview-only and can be removed.
- [ ] Save a populated rig, restart the app, reload it and confirm the slot arrangement and parameters persist.
- [ ] Load a schema 1–8 preset and confirm its historic layout remains available.
- [ ] Switch to landscape, restart the app and confirm landscape preference persists; repeat for portrait.
- [ ] Play audio through the rig while opening, editing and removing FX; confirm no audio-thread work is introduced by the UI refactor.

## Notes

- The custom category art is Flutter CustomPainter vector artwork, not external image assets.
- This milestone does not claim that catalogue-preview-only effects have native DSP implementations.
- Device-level orientation, audio continuity and APK verification remain release-gate checks.
