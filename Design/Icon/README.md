# App icon

- `AppIcon-master.svg` – source artwork (1024 canvas, macOS Big Sur grid: 824 px body, 185 px corner radius). Used for 64 px and up.
- `AppIcon-small.svg` – simplified variant (no brackets/glow, heavier strokes) so 16 and 32 px renditions stay legible.
- `AppIcon-1024-preview.png` – rendered preview.
- Regenerate the asset catalog: `pip install cairosvg pillow && python3 Scripts/generate_icons.py`.

Concept: scan-frame brackets (screen capture / recognition), text lines (recognized text), and a highlighted line with
selection handles (direct text selection), on a deep indigo-to-blue gradient with a faint scan glow.

## Xcode wiring
Add `PassiveOCR/Assets.xcassets` to the app target, and set in Build Settings:

    ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon

(XcodeGen: `settings: base: ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`, and list `PassiveOCR/Assets.xcassets` under `sources`.)
Optional Run Script build phase to fail the build if the icon is broken:

    "$SRCROOT/Scripts/verify_icon.sh" "$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME"
