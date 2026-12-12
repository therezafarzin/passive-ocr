# Architecture

```
SCStream (the one chosen window) ──frames──▶ FrameSampler ──LumaGrid──▶ AsyncStream(bufferingNewest 2)
        │ latest CVPixelBuffer                                      │
        ▼                                                           ▼
   FrameStore                                   DisplayPipeline (actor)
        ▲                                         ChangeDetector → TileScheduler → queue
        │ crop(region)                                              │ regions
        └──────────── FrameCropper ◀────────────────────────────────┤
                                                                    ▼
                                            OCREngine (Vision, detached task)
                                                                    │ [RecognizedLine]
                                                                    ▼
                                    TextIndex.replacing(region:) ──▶ OverlayView.updateIndex (main actor)

WindowTracker (5 Hz) ──▶ panel frame / visibility / resize-restart / window-closed
NSEvent monitors ──▶ MouseGate ──▶ panel.ignoresMouseEvents  (interactive only over text of a frontmost target window)
OverlayView mouse events ──▶ TextSelection ──▶ clipboard (OverlayManager)
```

## Capture
`AppController.chooseWindow()` presents the system picker (`SCContentSharingPicker`, single-window mode, our own app excluded).
The returned `SCContentFilter` is captured with one `SCStream`: BGRA at the window's native pixel size, shadows ignored (the image is
exactly the window frame), `queueDepth` 5, `minimumFrameInterval` from the performance profile, cursor hidden. Because the user selects
the window in system UI, no blanket Screen Recording permission is required. ScreenCaptureKit delivers frames only when content
changes, so a static window costs nothing. Only `.complete` frames are used. `WindowTracker` follows the window through
`CGWindowListCopyWindowInfo`: the overlay panel is moved with it, hidden when it is off-screen, capture restarts after a resize
(layout and coordinates depend on the size), and everything stops when the window closes.

## Change detection (`ChangeDetector`)
Each frame is reduced to a luma grid (8 pt cells, 4 samples per cell, no frame copy). Cells are grouped into 64 pt tiles. A tile
is *changed* if its mean luma moved > 3 or > 3 % of its cells moved by ≥ 18 levels (the second rule catches a subtitle
appearing on a flat background; the first ignores noise).

## Scheduling (`TileScheduler`)
* Changed tiles become *dirty*; dirty tiles form 8-connected clusters.
* A dirty tile becomes *ready* once it has been still for `stableDelay`; ready tiles form clusters that are recognized. Playing video never
  stabilizes → no OCR during playback; pausing → OCR after 0.2 – 0.9 s depending on profile. One animating tile (ad, caret) cannot block its surroundings.
* Rounds are rate-limited (`minInterval`). Regions are padded 48 pt, merged when overlapping, collapse to one full-screen pass
  if > 4 regions or > 60 % of the screen, and the lower 35 % of the display (subtitles) goes first.
* The pipeline sleeps until `nextWake`; there is no polling and no work while idle.

## Obsolete work
Queued regions overlapped by fresher ones are dropped. A finished OCR pass is discarded only if more than half of the tiles it covered
changed while it ran (scrolling, page switch); small animations do not invalidate it, and tiles that changed are re-queued anyway.
Results for untouched regions are reused: `TextIndex.replacing(region:)` swaps only the lines that overlap the recognized region.

## Recognition (`OCREngine`)
Tall regions are split into overlapping 700 pt bands (`RegionSplitter`), low-DPI windows are upscaled 2×, and duplicate lines from band overlaps are merged (`LineMerger`).
`VNRecognizeTextRequest` on each crop (accurate + language correction, or fast for Battery Saver). Word boxes come from
`VNRecognizedText.boundingBox(for:)` per whitespace token (CJK characters are one token each); the line's vertical extent is
applied to every word so highlights are uniform. Inside a word, character boundaries are interpolated linearly across the word box.

## Overlay and hit-testing
macOS cannot forward an event from one window to another app's window beneath it. A window is either click-through or not.
`MouseGate` therefore watches `mouseMoved` (global + local monitors, no Accessibility permission needed for mouse events) and sets
`ignoresMouseEvents = false` only while the pointer is within a recognized line (3 pt slop); the flip happens *before* the click, so the
first press already reaches the overlay. Safeguards: ⌥ forces click-through; a button already pressed when the pointer arrives
never flips the window; selection drags keep the window interactive until mouse-up.

The overlay is one panel exactly over the analyzed window, so view coordinates equal window-local points. Interactivity additionally requires the window to be the topmost window under the pointer (`NSWindow.windowNumber(at:belowWindowWithWindowNumber:)`), so text hidden behind another window never captures clicks.

The panel is `.borderless` + `.nonactivatingPanel`, `canBecomeKey = false` (the app underneath keeps keyboard focus, so
space / arrow shortcuts keep working), `.statusBar` level, `.canJoinAllSpaces + .fullScreenAuxiliary` so it appears over full-screen apps.
`OverlayView` is flipped and draws only selection highlights.

## Selection (`TextIndex`)
Words are flattened in reading order (rows by vertical overlap, then left→right) and grouped into paragraphs. A caret is
`(wordIndex, charOffset)`. `position(at:)` clamps to the nearest line, so dragging past the end of text or between lines behaves
like a text view. Output joins words with spaces (none between CJK), lines with `\n` (or spaces if configured), paragraphs always with `\n`.

## Coordinate spaces
Vision (normalized, bottom-left, per crop) → display-local points (top-left) → AppKit global (bottom-left, primary screen origin) → Quartz global
(top-left; click replay). All conversions are in `CoordinateMapper` and unit tested, including secondary displays left of / above the primary and
Retina pixel snapping.

## Lifecycle
The app is a regular app (Dock icon, main window, main menu) plus a menu bar item. `AppController` is the state machine
(off / starting / active / capture declined / error). It pauses on sleep and fast-user-switch and resumes the same window afterwards,
restarts capture if a stream stops unexpectedly or the window is resized, and stops when the window closes.
