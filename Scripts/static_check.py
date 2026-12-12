#!/usr/bin/env python3
"""Static verification usable without Xcode/Swift: Swift syntax (tree-sitter), project integrity, source/target membership."""
import glob, os, re, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
errors = []

# 1. Swift syntax
import tree_sitter_swift, tree_sitter
parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_swift.language()))
swift = sorted(glob.glob(f"{ROOT}/**/*.swift", recursive=True))
def first_error(node):
    if node.type == "ERROR" or node.is_missing: return node
    for c in node.children:
        e = first_error(c)
        if e: return e
for f in swift:
    src = open(f, "rb").read()
    tree = parser.parse(src)
    if tree.root_node.has_error:
        n = first_error(tree.root_node)
        errors.append(f"syntax: {os.path.relpath(f, ROOT)}:{n.start_point[0]+1}:{n.start_point[1]+1} near '{src[n.start_byte:n.end_byte][:40].decode(errors='ignore')}'")
print(f"swift files parsed: {len(swift)}")

# 2. pbxproj loads with an independent parser and every reference resolves
from pbxproj import XcodeProject
proj = XcodeProject.load(f"{ROOT}/PassiveOCR.xcodeproj/project.pbxproj")
objs = proj.objects
ids = set(objs.get_keys())
text = open(f"{ROOT}/PassiveOCR.xcodeproj/project.pbxproj").read()
for ref in set(re.findall(r"\b([0-9A-F]{24})\b", text)):
    if ref not in ids: errors.append(f"pbxproj: dangling id {ref}")
print("pbxproj objects:", len(ids))

# 3. every swift file on disk is in the right target(s), and every referenced file exists
def sources_of(target_name):
    t = next(t for t in objs.get_objects_in_section("PBXNativeTarget") if t.name == target_name)
    names = []
    for phase_id in t.buildPhases:
        ph = objs[phase_id]
        if ph.isa == "PBXSourcesBuildPhase":
            for bf in ph.files: names.append(objs[objs[bf].fileRef].path)
    return sorted(names)
app, tests = sources_of("PassiveOCR"), sources_of("PassiveOCRTests")
disk = lambda sub: sorted(os.path.basename(p) for p in glob.glob(f"{ROOT}/{sub}/**/*.swift", recursive=True))
exp_app = sorted(disk("PassiveOCR") + disk("Sources/PassiveOCRCore"))
exp_test = sorted(disk("Tests/PassiveOCRCoreTests") + disk("Sources/PassiveOCRCore"))
if app != exp_app: errors.append(f"app target sources mismatch: {set(exp_app) ^ set(app)}")
if tests != exp_test: errors.append(f"test target sources mismatch: {set(exp_test) ^ set(tests)}")
print(f"app target: {len(app)} sources, test target: {len(tests)} sources")

# 4. the app target must NOT import the package module, and Core must stay framework-free (Linux-portable)
for f in glob.glob(f"{ROOT}/PassiveOCR/**/*.swift", recursive=True):
    if "import PassiveOCRCore" in open(f).read(): errors.append(f"{f}: app files must not import PassiveOCRCore")
for f in glob.glob(f"{ROOT}/Sources/PassiveOCRCore/*.swift"):
    for imp in re.findall(r"^import (\w+)", open(f).read(), re.M):
        if imp != "Foundation": errors.append(f"{os.path.basename(f)} imports {imp}; Core may only import Foundation")

# 5. icon wiring
s = open(f"{ROOT}/PassiveOCR.xcodeproj/project.pbxproj").read()
for needle in ("ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon", "Assets.xcassets in Resources" if False else "folder.assetcatalog", "verify_icon.sh"):
    if needle not in s: errors.append(f"pbxproj missing: {needle}")
if not os.path.isfile(f"{ROOT}/PassiveOCR/Assets.xcassets/AppIcon.appiconset/Contents.json"): errors.append("AppIcon.appiconset missing")

if "LSUIElement" in s: errors.append("LSUIElement must not be set: the app opens a window and has a Dock icon")
print("\n".join("ERROR " + e for e in errors) if errors else "ALL STATIC CHECKS PASSED")
sys.exit(1 if errors else 0)
