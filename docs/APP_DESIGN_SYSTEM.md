# Tone Conquest App Design System

## Foundations

All shared UI foundations live in `app/lib/brand.dart` so the startup page, navigation, Community, Library, Tools, Settings, Rig Workspace, and routing stage use the same scale.

### Typography

Use `ToneTypeScale` semantic values rather than screen-local font-size literals. The scale separates metadata, captions, body copy, labels, titles, headings, and numeric performance readouts. Use `ToneTypography` from `app/lib/brand.dart` for font families: Space Grotesk for brand titles, mode names, preset names, and FX names; Inter for navigation, labels, buttons, and descriptions; and Roboto Mono for numeric values, BPM, and tuner readouts.

### Spacing

Use `ToneSpacing` for page insets, panel padding, card interiors, and repeated control gaps. The token scale includes fine gaps for dense controls and larger values for sections and full-page layouts. Keep diagram coordinates, meter geometry, and other purpose-built dimensions local to their component.

### Corner radii

Use `ToneRadii` for repeated shapes:
- Tiny and compact radii for small chips and pills.
- Control and tile radii for tappable controls and FX tiles.
- Panel and card radii for larger surfaces.
- Pill radius for fully rounded status indicators.

### Control dimensions

Use `ToneControlMetrics` for reusable controls and interaction targets. Interactive controls must expose at least a 44 px hit region. This includes navigation/mode selectors, FX endpoint actions, parameter paging, and branch toggles.

## Implementation rules

1. Reuse an existing token when a size has the same semantic role.
2. Add a named token before introducing a repeated size.
3. Avoid screen-specific font-size values.
4. Preserve custom physical dimensions only where they encode actual geometry, such as the 2×8 routing grid, diagram coordinates, meters, and responsive breakpoints.
5. Add or update widget coverage when a shared token changes an interactive component's dimensions.
