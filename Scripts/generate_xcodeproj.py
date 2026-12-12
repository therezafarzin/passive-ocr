#!/usr/bin/env python3
"""Generates PassiveOCR.xcodeproj (project.pbxproj + shared scheme) from the files on disk.
Re-run after adding/removing source files:  python3 Scripts/generate_xcodeproj.py
Override identifiers with env vars: BUNDLE_ID, TEAM_ID."""
import hashlib, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ = "PassiveOCR"
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.example.PassiveOCR")
TEAM_ID = os.environ.get("TEAM_ID", "")

def oid(name): return hashlib.md5(name.encode()).hexdigest()[:24].upper()

objects = {}   # id -> (isa, dict)
def add(key, isa, **fields):
    i = oid(key); objects[i] = (isa, fields); return i

def q(v):
    if isinstance(v, bool): return "1" if v else "0"
    if isinstance(v, int): return str(v)
    if isinstance(v, list): return "(\n" + "".join(f"\t\t\t\t{q(x)},\n" for x in v) + "\t\t\t)"
    if isinstance(v, dict): return "{\n" + "".join(f"\t\t\t\t{k} = {q(x)};\n" for k, x in v.items()) + "\t\t\t}"
    s = str(v)
    if re.fullmatch(r"[A-Za-z0-9_./]+", s): return s
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'

# ---------- file system -> groups ----------
FILETYPES = {".swift": "sourcecode.swift", ".xcassets": "folder.assetcatalog", ".entitlements": "text.plist.entitlements",
             ".plist": "text.plist.xml", ".md": "net.daringfireball.markdown"}
swift_files = {"app": [], "core": [], "tests": []}

def scan(rel, bucket):
    full = os.path.join(ROOT, rel)
    children = []
    for entry in sorted(os.listdir(full)):
        if entry.startswith("."): continue
        p = os.path.join(rel, entry)
        if os.path.isdir(os.path.join(ROOT, p)) and not entry.endswith(".xcassets"):
            children.append(scan(p, bucket))
        else:
            ext = os.path.splitext(entry)[1]
            ref = add("file:" + p, "PBXFileReference", lastKnownFileType=FILETYPES.get(ext, "text"),
                      path=entry, sourceTree="<group>")
            children.append(ref)
            if ext == ".swift": swift_files[bucket].append(ref)
    return add("group:" + rel, "PBXGroup", children=children, path=os.path.basename(rel), sourceTree="<group>")

app_group = scan("PassiveOCR", "app")
core_group = scan("Sources/PassiveOCRCore", "core")
tests_group = scan("Tests/PassiveOCRCoreTests", "tests")
# Groups for nested paths use only the last component; Sources/ and Tests/ need their real relative path.
objects[core_group][1]["path"] = "Sources/PassiveOCRCore"
objects[tests_group][1]["path"] = "Tests/PassiveOCRCoreTests"
objects[app_group][1]["name"] = "PassiveOCR"
objects[core_group][1]["name"] = "Core (shared logic)"
objects[tests_group][1]["name"] = "Tests"

readme = add("file:README.md", "PBXFileReference", lastKnownFileType="net.daringfireball.markdown", path="README.md", sourceTree="<group>")
scripts_files = []
for f in sorted(os.listdir(os.path.join(ROOT, "Scripts"))):
    scripts_files.append(add("file:Scripts/" + f, "PBXFileReference", lastKnownFileType="text.script.sh" if f.endswith(".sh") else "text.script.python",
                             path=f, sourceTree="<group>"))
scripts_group = add("group:Scripts", "PBXGroup", children=scripts_files, path="Scripts", sourceTree="<group>")

app_product = add("product:app", "PBXFileReference", explicitFileType="wrapper.application", includeInIndex=0,
                  path=f"{PROJ}.app", sourceTree="BUILT_PRODUCTS_DIR")
test_product = add("product:tests", "PBXFileReference", explicitFileType="wrapper.cfbundle", includeInIndex=0,
                   path=f"{PROJ}Tests.xctest", sourceTree="BUILT_PRODUCTS_DIR")
products = add("group:Products", "PBXGroup", children=[app_product, test_product], name="Products", sourceTree="<group>")
main_group = add("group:main", "PBXGroup", children=[readme, app_group, core_group, tests_group, scripts_group, products], sourceTree="<group>")

# ---------- build phases ----------
def build_files(tag, refs):
    return [add(f"bf:{tag}:{r}", "PBXBuildFile", fileRef=r) for r in refs]

app_sources = swift_files["app"] + swift_files["core"]
assets_ref = next(i for i, (isa, f) in objects.items() if isa == "PBXFileReference" and f.get("path") == "Assets.xcassets")
app_src_bf = build_files("app", app_sources)
app_res_bf = build_files("appres", [assets_ref])
app_phase_src = add("phase:app:src", "PBXSourcesBuildPhase", buildActionMask=2147483647, files=app_src_bf, runOnlyForDeploymentPostprocessing=0)
app_phase_fw = add("phase:app:fw", "PBXFrameworksBuildPhase", buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)
app_phase_res = add("phase:app:res", "PBXResourcesBuildPhase", buildActionMask=2147483647, files=app_res_bf, runOnlyForDeploymentPostprocessing=0)
app_phase_script = add("phase:app:script", "PBXShellScriptBuildPhase", buildActionMask=2147483647, files=[],
                       inputFileListPaths=[], inputPaths=[], name="Verify App Icon", outputFileListPaths=[], outputPaths=[],
                       runOnlyForDeploymentPostprocessing=0, shellPath="/bin/bash",
                       shellScript='"$SRCROOT/Scripts/verify_icon.sh" "$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME"\n',
                       alwaysOutOfDate=1)

test_sources = swift_files["tests"] + swift_files["core"]
test_src_bf = build_files("test", test_sources)
test_phase_src = add("phase:test:src", "PBXSourcesBuildPhase", buildActionMask=2147483647, files=test_src_bf, runOnlyForDeploymentPostprocessing=0)
test_phase_fw = add("phase:test:fw", "PBXFrameworksBuildPhase", buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)
test_phase_res = add("phase:test:res", "PBXResourcesBuildPhase", buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)

# ---------- build settings ----------
common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ANALYZER_NONNULL": "YES", "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO", "ENABLE_STRICT_OBJC_MSGSEND": "YES", "ENABLE_USER_SCRIPT_SANDBOXING": "NO",
    "GCC_NO_COMMON_BLOCKS": "YES", "MACOSX_DEPLOYMENT_TARGET": "14.2", "SDKROOT": "macosx", "SWIFT_VERSION": "5.0",
}
debug = dict(common, DEBUG_INFORMATION_FORMAT="dwarf", ENABLE_TESTABILITY="YES", GCC_DYNAMIC_NO_PIC="NO", GCC_OPTIMIZATION_LEVEL="0",
             MTL_ENABLE_DEBUG_INFO="INCLUDE_SOURCE", ONLY_ACTIVE_ARCH="YES", SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG",
             SWIFT_OPTIMIZATION_LEVEL="-Onone")
release = dict(common, DEBUG_INFORMATION_FORMAT="dwarf-with-dsym", ENABLE_NS_ASSERTIONS="NO", MTL_ENABLE_DEBUG_INFO="NO",
               SWIFT_COMPILATION_MODE="wholemodule")
app_settings = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "CODE_SIGN_ENTITLEMENTS": "PassiveOCR/PassiveOCR.entitlements",
    "CODE_SIGN_IDENTITY": "-" if not TEAM_ID else "Apple Development", "CODE_SIGN_STYLE": "Automatic",
    "COMBINE_HIDPI_IMAGES": "YES", "CURRENT_PROJECT_VERSION": "1", "DEVELOPMENT_TEAM": TEAM_ID,
    "ENABLE_HARDENED_RUNTIME": "YES", "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_KEY_CFBundleDisplayName": "Passive OCR", "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.utilities",
    "INFOPLIST_KEY_NSHumanReadableCopyright": "Copyright © 2026. All rights reserved.",
    "INFOPLIST_KEY_NSPrincipalClass": "NSApplication",
    "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/../Frameworks", "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID, "PRODUCT_NAME": "$(TARGET_NAME)", "SWIFT_EMIT_LOC_STRINGS": "NO",
}
test_settings = {
    "CODE_SIGN_IDENTITY": "-", "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "GENERATE_INFOPLIST_FILE": "YES",
    "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/../Frameworks @loader_path/../Frameworks", "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + ".Tests", "PRODUCT_NAME": "$(TARGET_NAME)", "SWIFT_EMIT_LOC_STRINGS": "NO",
}
if not TEAM_ID: app_settings.pop("DEVELOPMENT_TEAM")

def configs(tag, dbg, rel):
    d = add(f"cfg:{tag}:Debug", "XCBuildConfiguration", buildSettings=dbg, name="Debug")
    r = add(f"cfg:{tag}:Release", "XCBuildConfiguration", buildSettings=rel, name="Release")
    return add(f"cfglist:{tag}", "XCConfigurationList", buildConfigurations=[d, r], defaultConfigurationIsVisible=0, defaultConfigurationName="Release")

proj_cfg = configs("project", debug, release)
app_cfg = configs("app", app_settings, app_settings)
test_cfg = configs("tests", test_settings, test_settings)

app_target = add("target:app", "PBXNativeTarget", buildConfigurationList=app_cfg,
                 buildPhases=[app_phase_src, app_phase_fw, app_phase_res, app_phase_script], buildRules=[], dependencies=[],
                 name=PROJ, productName=PROJ, productReference=app_product, productType="com.apple.product-type.application")
test_target = add("target:tests", "PBXNativeTarget", buildConfigurationList=test_cfg,
                  buildPhases=[test_phase_src, test_phase_fw, test_phase_res], buildRules=[], dependencies=[],
                  name=PROJ + "Tests", productName=PROJ + "Tests", productReference=test_product,
                  productType="com.apple.product-type.bundle.unit-test")

project = add("project", "PBXProject",
              attributes={"BuildIndependentTargetsInParallel": 1, "LastSwiftUpdateCheck": 1500, "LastUpgradeCheck": 1500},
              buildConfigurationList=proj_cfg, compatibilityVersion="Xcode 14.0", developmentRegion="en", hasScannedForEncodings=0,
              knownRegions=["en", "Base"], mainGroup=main_group, productRefGroup=products, projectDirPath="", projectRoot="",
              targets=[app_target, test_target])

# ---------- serialize ----------
out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {\n\t};", "\tobjectVersion = 56;", "\tobjects = {", ""]
for isa in ["PBXBuildFile", "PBXFileReference", "PBXFrameworksBuildPhase", "PBXGroup", "PBXNativeTarget", "PBXProject",
            "PBXResourcesBuildPhase", "PBXShellScriptBuildPhase", "PBXSourcesBuildPhase", "XCBuildConfiguration", "XCConfigurationList"]:
    out.append(f"/* Begin {isa} section */")
    for i, (kind, fields) in sorted(objects.items()):
        if kind != isa: continue
        body = f"\t\t{i} = {{isa = {isa}; " if isa in ("PBXBuildFile", "PBXFileReference") else f"\t\t{i} = {{\n\t\t\tisa = {isa};\n"
        if isa in ("PBXBuildFile", "PBXFileReference"):
            body += "".join(f"{k} = {q(v)}; " for k, v in fields.items()) + "};"
        else:
            body += "".join(f"\t\t\t{k} = {q(v)};\n" for k, v in fields.items()) + "\t\t};"
        out.append(body)
    out.append(f"/* End {isa} section */\n")
out += ["\t};", f"\trootObject = {project};", "}", ""]
os.makedirs(os.path.join(ROOT, f"{PROJ}.xcodeproj/xcshareddata/xcschemes"), exist_ok=True)
with open(os.path.join(ROOT, f"{PROJ}.xcodeproj/project.pbxproj"), "w") as f: f.write("\n".join(out))

def ref(target, name, product):
    return (f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target}" BuildableName = "{product}" '
            f'BlueprintName = "{name}" ReferencedContainer = "container:{PROJ}.xcodeproj"></BuildableReference>')
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref(app_target, PROJ, PROJ + ".app")}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            {ref(test_target, PROJ + "Tests", PROJ + "Tests.xctest")}
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref(app_target, PROJ, PROJ + ".app")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref(app_target, PROJ, PROJ + ".app")}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug"></AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"></ArchiveAction>
</Scheme>
'''
with open(os.path.join(ROOT, f"{PROJ}.xcodeproj/xcshareddata/xcschemes/{PROJ}.xcscheme"), "w") as f: f.write(scheme)
print(f"Generated {PROJ}.xcodeproj: {len(app_sources)} app sources, {len(test_sources)} test sources")
