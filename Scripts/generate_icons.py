#!/usr/bin/env python3
"""Renders AppIcon.appiconset from Design/Icon/*.svg. Run: python3 Scripts/generate_icons.py"""
import json, os, io, cairosvg
from PIL import Image, ImageFilter
def render(path, px):
    img = Image.open(io.BytesIO(cairosvg.svg2png(url=path, output_width=px, output_height=px))).convert("RGBA")
    if px >= 128:  # Apple-style soft shadow under the body (renderer ignores SVG blur)
        a = img.split()[3]
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        sh.putalpha(a.point(lambda v: int(v * 0.40)))
        sh = sh.filter(ImageFilter.GaussianBlur(px * 0.014))
        sh = Image.composite(sh, sh, sh)
        off = Image.new("RGBA", img.size, (0, 0, 0, 0)); off.paste(sh, (0, int(px * 0.012)))
        img = Image.alpha_composite(off, img)
    return img

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = os.path.join(root, "Design", "Icon")
out = os.path.join(root, "PassiveOCR", "Assets.xcassets", "AppIcon.appiconset")
os.makedirs(out, exist_ok=True)
images = []
for pt in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        px = pt * scale
        svg = "AppIcon-small.svg" if px <= 64 else "AppIcon-master.svg"
        name = f"icon_{pt}x{pt}@{scale}x.png" if scale == 2 else f"icon_{pt}x{pt}.png"
        render(os.path.join(src, svg), px).save(os.path.join(out, name))
        images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pt}x{pt}"})
with open(os.path.join(out, "Contents.json"), "w") as f:
    json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
render(os.path.join(src, "AppIcon-master.svg"), 1024).save(os.path.join(src, "AppIcon-1024-preview.png"))
with open(os.path.join(root, "PassiveOCR", "Assets.xcassets", "Contents.json"), "w") as f:
    json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)
print("Generated", len(images), "icon images")
