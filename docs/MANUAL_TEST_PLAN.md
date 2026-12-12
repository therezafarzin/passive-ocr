# Manual test plan (run on a real Mac)

Preparation: build, run, choose a window with the picker. Preferences ▸ Diagnostics ▸ **Show text outlines** is
useful for the first pass (green boxes appear around recognized words).

## 1. Launch, picker and status
- [ ] Opening the app from /Applications shows the main window and a Dock icon (plus the menu bar icon). Clicking the Dock icon after closing the window shows it again.
- [ ] "Choose Window to Analyze…" shows the system picker listing windows only (not displays); our own window is not listed.
- [ ] After picking, the status dot turns **red**, the menu bar icon turns red, status says Analyzing “App – Title”. Only that window is captured (check Activity Monitor: low CPU).
- [ ] Moving the target window moves the overlay with it (text outlines stay on the words). Resizing re-recognizes after ~0.5 s.
- [ ] Minimizing or switching to another Space hides the overlay; closing the window stops analysis.
- [ ] Stop returns everything to idle, no overlay remains, CPU ≈ 0. Quit while active exits cleanly.

## 2. Direct selection (the core requirement)
- [ ] Open a local video with burned-in or soft subtitles (QuickTime/IINA/VLC/YouTube). Play, then pause. Within ≈0.2–0.9 s (profile) outlines appear on the subtitle.
- [ ] Without touching anything else, drag across the subtitle: highlight follows the pointer; on release "Copied" appears; ⌘V elsewhere pastes the exact text.
- [ ] Double-click selects one word (no trailing punctuation); triple-click the sentence; quadruple-click the paragraph.
- [ ] Drag across two subtitle lines: pasted text has a line break (or a space if "Join wrapped lines" is on).
- [ ] Drag from the middle of one word to the middle of another: only the covered characters are copied (±1 char tolerance).
- [ ] Right-click a selection: Copy, Look Up and Search work.
- [ ] Selection persists until you click elsewhere or the text changes (resume video → selection clears).

## 2b. Recognition quality (the previous weak point)
- [ ] A page with a blinking caret or animated ad still gets its text recognized (outlines appear around the other text within a second).
- [ ] Small body text, code, and dark-mode text are found; scroll a long page and stop: new text is recognized once.
- [ ] A very tall window (>1500 pt) is recognized end to end, with no doubled lines where bands overlap.
- [ ] Switch language/profile in the menu: recognition refreshes; compare Battery Saver (fast) vs Balanced (accurate).

## 3. Click-through
- [ ] Windows stacked above the target: text of the target that is covered by another window never captures clicks.
- [ ] With text on screen, buttons, menus, video controls, scrollbars, and text fields **not** over recognized text all work normally.
- [ ] Holding ⌥ over recognized text lets a click reach the app below (e.g. a web link opens).
- [ ] Start dragging a slider or window elsewhere and sweep over text: the overlay does not hijack the drag.
- [ ] With *Forward plain clicks* on and the optional permission granted: single-clicking a subtitle toggles video play/pause; dragging still selects.
- [ ] Keyboard shortcuts of the frontmost app (space, arrows) still work after selecting text (overlay never takes focus).

## 4. Performance (Activity Monitor, Balanced profile)
- [ ] Static screen: Passive OCR ≈ 0 % CPU.
- [ ] Playing a 1080p/4K video: CPU stays low (capture + luma sampling only); Diagnostics ▸ "OCR runs" does **not** climb during playback.
- [ ] Pause: exactly one OCR pass; Last OCR latency in Diagnostics (expect tens to low hundreds of ms for the subtitle region on M-series).
- [ ] Scrolling a long web page then stopping: OCR runs once after you stop.
- [ ] Switch profiles: Battery Saver is slower to react and uses less CPU; Responsive reacts fastest.
- [ ] Memory stays flat over 10 minutes of use.

## 5. Displays and Spaces
- [ ] Target window on a secondary display (left of and above the primary): the overlay sits exactly on it and selection works.
- [ ] Display with different scale (Retina + non-Retina): boxes sit exactly on the words.
- [ ] Full-screen apps and other Spaces: overlay appears and works (Safari/Chrome full-screen video).
- [ ] Drag the target window between a Retina and a non-Retina display: boxes still sit on the words (capture restarts if the size changes).
- [ ] Sleep/wake and lock/unlock: capture resumes on the same window without user action; nothing runs while asleep.

## 6. Settings and launch
- [ ] Language menu: choose German or Japanese content; recognition changes after a moment.
- [ ] Minimum confidence slider changes how much junk is selectable.
- [ ] Launch at login toggle appears in System Settings ▸ General ▸ Login Items (opt-in, off by default).
- [ ] Auto-copy off: selecting shows "Selected – right-click to copy" and does not touch the clipboard.

## 7. Icon
- [ ] Dock/Finder/Spotlight/Launchpad/app switcher/Get Info show the custom icon. Build log shows "AppIcon: built app OK".

## 8. Known-limit checks (expected to NOT work)
- [ ] DRM video: nothing recognized (documented).
- [ ] Plain click on recognized text without ⌥ and without click forwarding is consumed (documented).
