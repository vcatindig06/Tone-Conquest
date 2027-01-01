# Tone Conquest Rig Workspace UI Guide

## Layout scale
- Typography, spacing, radii, and touch targets use shared tokens in brand.dart: ToneTypeScale, ToneSpacing, ToneRadii, and ToneControlMetrics.
- Reuse semantic text tokens for page headings, body copy, metadata, control labels, and numeric readouts across the app.
- Use 20 px page insets for standard application pages.
- Use 12–16 px for compact rig panels and 20–24 px for full-screen editing.
- Primary labels should remain at least 12 px; metadata should remain at least 9 px.
- Interactive controls should provide a minimum 44 px hit area.
- The app theme and workspace use the `ToneTypography` font roles and `ToneTypeScale`; avoid introducing per-screen font-size literals.

## Parameter pages
- Display no more than five parameters on a page.
- Provide previous/next controls and a visible page count when more than five parameters exist.
- Provide full-screen editing and a return-to-normal control.
- Use dropdowns for discrete multi-choice parameters, including EQ filter type.

## Routing
- The default signal lanes are straight.
- In 1 / In 2 and Out 1 / Out 2 are interactive fixed endpoints, not effect blocks.
- Selecting an endpoint exposes an explicit add-routing-effect action; insertion targets the same signal lane.
- Endpoint labels are ports only and never consume an FX slot. Output routing effects remain in the Routing catalogue.
- Secondary rows remain disconnected until the user creates a split.
- Open split paths use straight, orthogonal splitter and mixer legs; no curved line segments are used.
- The native two-row grid processes both populated rows independently and sums them to their selected output bus.

## NAM
- The NAM capture block is a separate effect in the NAM category.
- Manage `.nam` captures in Library; choose an uploaded capture from the NAM family in the FX chooser or change it from the NAM block. NAM is an independent native stage and can coexist with a regular Amp block.
- The block title shows the capture name and its panel header reads `NEURAL AMP MODELER`.


## App-wide component sizing
- Use named `ToneSpacing` tokens for all page, card, panel, and inline gaps. Keep one-off physical dimensions only for diagrams and audio-meter geometry.
- Use `ToneRadii` tokens for repeated control, tile, panel, and card corners.
- Use `ToneControlMetrics` for reusable control dimensions. Interactive hit areas must be at least 44 px, including compact mode controls, branch toggles, and parameter paging.
- Avoid adding new raw numeric spacing or radius values to reusable widgets. Add a semantic token first when a new size is genuinely required.


## Stomp family assignments
- A family assignment (Cab or EQ) targets every matching bypass-capable block currently in the active rig, not only the first match.
- A switch enables all assigned blocks when all are bypassed; otherwise it bypasses all assigned blocks.
- Unassigned blocks are never changed by a family switch.
- Persist switch assignments and active scene selection with the current preset/session.
