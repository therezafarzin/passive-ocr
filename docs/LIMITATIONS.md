# Limitations (things public macOS APIs cannot do)

1. **Protected video (DRM)** – Netflix, Apple TV+, Disney+ and similar render as black in ScreenCaptureKit. Nothing can be
   recognized, and no workaround is attempted. Subtitles *burned into* unprotected video (local files, YouTube) work.
2. **No event pass-through** – a window cannot hand a click to the window below. The overlay is click-through except over recognized text, so a **plain
   single click on recognized text is consumed by the overlay**. Mitigations: hold **⌥** to click through; enable
   *Forward plain clicks to the app underneath* (replays the click with `CGEvent`; requires the optional "post event" / Accessibility permission).
   Without it, click-to-pause *on top of a subtitle* and clicking links in a web page require ⌥.
3. **⌘C** – keyboard focus stays with the app underneath (deliberately), so ⌘C is not seen by this app. Text is copied automatically on mouse-up instead
   (switchable in Preferences; then use right-click ▸ Copy). A global ⌘C hook would need Input Monitoring and would race with the other app's own copy.
4. **Cursor shape** – the I-beam is set through a tracking area on a non-key, non-activating window. macOS may revert it to the underlying app's cursor for a moment.
5. **One window at a time** – the system picker is used in single-window mode. Choose another window to switch. macOS shows its own
   "sharing" indicator while a window is captured; that is system behavior and cannot be hidden. Access is granted by the picker per
   window; if macOS asks for Screen & System Audio Recording anyway, allow it. Ad-hoc ("Sign to Run Locally") builds may lose a grant on
   every rebuild; sign with a development team.
6. **Sandbox** – the app is not sandboxed: a sandboxed app cannot rely on global mouse monitoring and click replay. Distribution outside the Mac App Store
   with Developer ID + notarization is the intended route.
7. **Glyph geometry** – Vision gives word boxes; positions of characters *inside* a word are interpolated linearly, so a drag may land ±1 character off in
   words with very uneven glyph widths (e.g. "illl" vs "WWWW").
8. **Reading order** – multi-column layouts are ordered row-by-row; a selection spanning columns reads across them.
9. **Windows excluded from capture** – some apps mark windows as non-capturable; these cannot be picked or read.
   **Occlusion/Spaces** – text hidden behind another window never captures clicks (the target must be topmost under the pointer);
   a window on another Space or minimized is not on screen, so its overlay is hidden.
10. **Our own windows** – our app is excluded from the picker by design.
13. **macOS version** – requires macOS 14.2+ (`SCContentFilter.includedWindows`).
11. **Languages** – limited to Vision's supported recognition languages (listed in the menu). Vertical text is recognized less reliably.
12. **Moving text** – scrolling or animated text is recognized only after it comes to rest (by design, to save CPU).
