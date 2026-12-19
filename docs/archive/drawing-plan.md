# Plan III: drawing over the replay

Written 2026-12-19 after plan II (`docs/archive/next-plan.md`) was closed. The new version adds one thing: drawing over the radar and the statistics cards while watching a round. The rest of the app does not change; any change outside the list below needs the owner's confirmation before it is implemented.

## 1. Owner's decisions

- Opening the tool does **not** pause the replay: one can draw both on pause and during playback. Pause, speed and the timeline work while the tool is open.
- The drawing stays on the screen (also after the tool is closed) until the round screen is left; it is not written to disk.
- Tools: colour, opacity and line width; pen, line, square, circle; an eraser with two modes to choose from (under the finger or the whole object); "Undo"; "Clear all".
- Not done: redo, text, arrows, fill, saving and export, attachment to a tick.

## 2. How it works

- `Domain/DrawingBoard.swift`: pure logic (style, strokes, undo steps, anchoring). `Views/DrawingOverlay.swift`: the `Canvas` and the gesture. `Views/DrawingToolbar.swift`: the mode button and the palette in the navigation bar. Of the old code only `Views/ReplayView.swift` changes. `Views/EdgeSwipeBlocker.swift`: see sec. 4.
- **Coordinates.** An element is attached to the region where it was started (radar, CT cards, T cards), points and width are stored as fractions of the region's width. A drawing on the map stays in place when the screen rotates, the legend opens or a panel is hidden. A drawing on the cards is visible only in the layout (wide or narrow) where it was made; a hidden panel hides it too.
- **Opacity** applies to the whole stroke (`drawLayer`), self-intersections are not darker.
- **Controls** (timeline, pause, speed) are excluded from the drawing area. While drawing, touching a card draws and does not select the player.
- **Undo.** A step is a stroke, a shape, an eraser movement or "Clear all". A single touch interrupted by the system does not become a step.
- **Playback.** The layer does not depend on the replay tick, the 30 Hz timer does not redraw it.
- **Eraser.** Touching its button selects the eraser and opens its settings (mode and size); they are not in "Line style", and the size does not depend on the line width (owner's decision). Under the finger: the trace is added to every touched element in its own coordinates and cut out (`destinationOut`), what is drawn later is not affected; an element erased completely is removed. Whole object: the distance from the trace to the outline is at most the eraser radius plus half of the line width, erased parts do not count.

## 3. Stages

One stage is one branch and one PR; push, PR and merge after the owner's "yes". Test rules: `docs/archive/next-plan.md`, sec. 7.

- **D1. Mode, pen, style** (`feature/drawing-pen`). **Done** and checked on iPad 7 (`docs/summary.md`, plan III).
- **D2. Shapes and eraser** (`feature/drawing-shapes-eraser`). Line, square, circle, both eraser modes. **Done** (`docs/summary.md`, plan III); the unit tests passed on iPad 7, the owner checked the shapes and the eraser on it by hand.

## 4. Gestures from the left screen edge

The system took a stroke started in the margin left of the cards for the "back" gesture: the round closed and the drawing was lost. By the owner's decision (2026-12-19) the system edge gestures ("back" and opening the match list) are disabled only while the drawing tool is open (`Views/EdgeSwipeBlocker.swift`); the "back" button works, and the gestures return after the tool is closed. The gesture recognizers themselves are disabled, not `presentsWithGesture`: it also hides the match list button (a D1 bug, fixed in D2).
