#!/usr/bin/env python3
"""Generate the SwiftUI app project. Build the vendored core with build_core.py first."""
from hashlib import sha1
from pathlib import Path

root = Path(__file__).resolve().parents[1]
objects = []

def ident(value):
    return sha1(value.encode()).hexdigest()[:24].upper()

def add(name, value):
    objects.append(f"\t\t{ident(name)} = {{ {value} }};")
    return ident(name)

def ids(items):
    return "(" + ", ".join(items) + ",)"

sources = sorted((root / "XampIOS").rglob("*.swift"))
source_refs, build_refs = [], []
for path in sources:
    name = str(path.relative_to(root))
    ref = add("file:" + name, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{name}"; sourceTree = SOURCE_ROOT;')
    source_refs.append(ref)
    build_refs.append(add("build:" + name, f"isa = PBXBuildFile; fileRef = {ref};"))
asset = add("assets", 'isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = XampIOS/Resources/Assets.xcassets; sourceTree = SOURCE_ROOT;')
asset_build = add("assets-build", f"isa = PBXBuildFile; fileRef = {asset};")
icon_ref = add("glass-icon", 'isa = PBXFileReference; lastKnownFileType = folder.icon; path = XampIOS/Resources/XampGlass.icon; sourceTree = SOURCE_ROOT;')
icon_build = add("glass-icon-build", f"isa = PBXBuildFile; fileRef = {icon_ref};")
privacy_ref = add("privacy-manifest", 'isa = PBXFileReference; lastKnownFileType = text.xml; path = XampIOS/Resources/PrivacyInfo.xcprivacy; sourceTree = SOURCE_ROOT;')
privacy_build = add("privacy-manifest-build", f"isa = PBXBuildFile; fileRef = {privacy_ref};")
audio_ref = add("launch-audio", 'isa = PBXFileReference; lastKnownFileType = audio.mp3; path = XampIOS/Resources/Audio/xamp.mp3; sourceTree = SOURCE_ROOT;')
audio_build = add("launch-audio-build", f"isa = PBXBuildFile; fileRef = {audio_ref};")
opencc_ref = add("opencc-resources", 'isa = PBXFileReference; lastKnownFileType = folder; path = XampIOS/Resources/OpenCC; sourceTree = SOURCE_ROOT;')
opencc_build = add("opencc-resources-build", f"isa = PBXBuildFile; fileRef = {opencc_ref};")
mecab_ref = add("mecab-resources", 'isa = PBXFileReference; lastKnownFileType = folder; path = XampIOS/Resources/MeCab; sourceTree = SOURCE_ROOT;')
mecab_build = add("mecab-resources-build", f"isa = PBXBuildFile; fileRef = {mecab_ref};")
karaoke_ref = add("karaoke-model", 'isa = PBXFileReference; lastKnownFileType = folder; path = Models/Karaoke/htdemucs_core.mlmodelc; sourceTree = SOURCE_ROOT;')
karaoke_build = add("karaoke-model-build", f"isa = PBXBuildFile; fileRef = {karaoke_ref};")
font_refs, font_builds = [], []
for path in sorted((root / "XampIOS/Resources/Fonts").glob("*")):
    name = str(path.relative_to(root))
    kind = "file" if path.suffix == ".otf" else "text"
    ref = add("file:" + name, f'isa = PBXFileReference; lastKnownFileType = {kind}; path = "{name}"; sourceTree = SOURCE_ROOT;')
    font_refs.append(ref)
    font_builds.append(add("build:" + name, f"isa = PBXBuildFile; fileRef = {ref};"))
core_notice = add("core-license", 'isa = PBXFileReference; lastKnownFileType = text; path = XampIOS/Resources/Core-Licenses.txt; sourceTree = SOURCE_ROOT;')
core_notice_build = add("core-license-build", f"isa = PBXBuildFile; fileRef = {core_notice};")
test_file = add("test-file", 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = Tests/LibraryModelTests.swift; sourceTree = SOURCE_ROOT;')
test_build = add("test-build", f"isa = PBXBuildFile; fileRef = {test_file};")
app_product = add("app-product", 'isa = PBXFileReference; explicitFileType = wrapper.application; path = XampIOS.app; sourceTree = BUILT_PRODUCTS_DIR;')
test_product = add("test-product", 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = XampIOSTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
core_ref = add("core-framework", 'isa = PBXFileReference; lastKnownFileType = wrapper.xcframework; path = build/XampCore/XampCore.xcframework; sourceTree = SOURCE_ROOT;')
core_build = add("core-framework-build", f"isa = PBXBuildFile; fileRef = {core_ref};")
app_frameworks = add("app-frameworks", f"isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = {ids([core_build])}; runOnlyForDeploymentPostprocessing = 0;")
fixture_ref = add("test-fixtures", 'isa = PBXFileReference; lastKnownFileType = folder; path = Tests/Fixtures; sourceTree = SOURCE_ROOT;')
fixture_build = add("test-fixtures-build", f"isa = PBXBuildFile; fileRef = {fixture_ref};")
test_resources = add("test-resources", f"isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {ids([fixture_build])}; runOnlyForDeploymentPostprocessing = 0;")
product_group = add("products", f"isa = PBXGroup; children = {ids([app_product, test_product])}; name = Products; sourceTree = \"<group>\";")
main_group = add("main-group", f'isa = PBXGroup; children = {ids(source_refs + font_refs + [asset, icon_ref, audio_ref, opencc_ref, mecab_ref, karaoke_ref, privacy_ref, core_ref, core_notice, test_file, fixture_ref, product_group])}; sourceTree = "<group>";')
app_sources = add("app-sources", f"isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {ids(build_refs)}; runOnlyForDeploymentPostprocessing = 0;")
app_resources = add("app-resources", f"isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {ids([asset_build, icon_build, audio_build, opencc_build, mecab_build, karaoke_build, privacy_build, core_notice_build] + font_builds)}; runOnlyForDeploymentPostprocessing = 0;")

test_sources = add("test-sources", f"isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {ids([test_build])}; runOnlyForDeploymentPostprocessing = 0;")
test_frameworks = add("test-frameworks", "isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;")

def configurations(name, extra):
    configs = []
    for mode in ["Debug", "Release"]:
        settings = {
            "CLANG_ENABLE_MODULES": "YES",
            "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
            "SDKROOT": "iphoneos",
            "ARCHS": "arm64",
            "SWIFT_VERSION": "6.0",
            "SWIFT_STRICT_CONCURRENCY": "complete",
            "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
            "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"' if mode == "Debug" else '"-O"',
            "DEBUG_INFORMATION_FORMAT": "dwarf" if mode == "Debug" else '"dwarf-with-dsym"',
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"' if mode == "Debug" else '""',
            "ENABLE_TESTABILITY": "YES" if mode == "Debug" else "NO",
        }
        settings.update(extra)
        body = " ".join(f"{k} = {v};" for k, v in settings.items())
        configs.append(add(name + mode, f"isa = XCBuildConfiguration; buildSettings = {{ {body} }}; name = {mode};"))
    return add(name + "-config-list", f"isa = XCConfigurationList; buildConfigurations = {ids(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;")

project_config = configurations("project", {})
app_config = configurations("app", {
    "PRODUCT_BUNDLE_IDENTIFIER": "com.billlin0904.xamp.ios",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "CODE_SIGN_STYLE": "Automatic",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "XampIOS/Resources/Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": '"XAMP 2"',
    "INFOPLIST_KEY_UIFileSharingEnabled": "YES",
    "INFOPLIST_KEY_LSSupportsOpeningDocumentsInPlace": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": '"UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"',
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": '"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"',
    "TARGETED_DEVICE_FAMILY": '"1,2"',
    "MARKETING_VERSION": "1.7.0",
    "CURRENT_PROJECT_VERSION": "27",
    "ASSETCATALOG_COMPILER_APPICON_NAME": "XampGlass",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "OTHER_LDFLAGS": '"$(inherited) -ObjC -lc++ -lz -framework AudioToolbox -framework CoreFoundation -framework Accelerate"',
    "LD_RUNPATH_SEARCH_PATHS": '"$(inherited) @executable_path/Frameworks"',
})
test_config = configurations("tests", {
    "PRODUCT_BUNDLE_IDENTIFIER": "com.billlin0904.xamp.ios.tests",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "GENERATE_INFOPLIST_FILE": "YES",
    "TARGETED_DEVICE_FAMILY": '"1,2"',
    "TEST_HOST": '"$(BUILT_PRODUCTS_DIR)/XampIOS.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/XampIOS"',
    "BUNDLE_LOADER": '"$(TEST_HOST)"',
    "LD_RUNPATH_SEARCH_PATHS": '"$(inherited) @executable_path/Frameworks @loader_path/Frameworks"',
})
project_id, app_id = ident("project"), ident("app-target")
proxy = add("test-proxy", f"isa = PBXContainerItemProxy; containerPortal = {project_id}; proxyType = 1; remoteGlobalIDString = {app_id}; remoteInfo = XampIOS;")
dependency = add("test-dependency", f"isa = PBXTargetDependency; target = {app_id}; targetProxy = {proxy};")
app_target = add("app-target", f'isa = PBXNativeTarget; buildConfigurationList = {app_config}; buildPhases = {ids([app_sources, app_frameworks, app_resources])}; buildRules = (); dependencies = (); name = XampIOS; productName = XampIOS; productReference = {app_product}; productType = "com.apple.product-type.application";')
test_target = add("test-target", f'isa = PBXNativeTarget; buildConfigurationList = {test_config}; buildPhases = {ids([test_sources, test_frameworks, test_resources])}; buildRules = (); dependencies = {ids([dependency])}; name = XampIOSTests; productName = XampIOSTests; productReference = {test_product}; productType = "com.apple.product-type.bundle.unit-test";')
add("project", f'isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 2660; TargetAttributes = {{ {app_id} = {{ CreatedOnToolsVersion = 26.6; }}; }}; }}; buildConfigurationList = {project_config}; compatibilityVersion = "Xcode 14.0"; developmentRegion = zh_TW; hasScannedForEncodings = 0; knownRegions = (en, zh_TW, Base,); mainGroup = {main_group}; productRefGroup = {product_group}; projectDirPath = ""; projectRoot = ""; targets = {ids([app_target, test_target])};')
output = '// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n' + "\n".join(objects) + f'\n\t}};\n\trootObject = {project_id};\n}}\n'
(root / "XampIOS.xcodeproj/project.pbxproj").write_text(output)
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2660" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_target}" BuildableName="XampIOS.app" BlueprintName="XampIOS" ReferencedContainer="container:XampIOS.xcodeproj"/>
    </BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="NO"><EnvironmentVariables><EnvironmentVariable key="XAMP_DISABLE_SYSTEM_CONTROLS" value="1" isEnabled="YES"/></EnvironmentVariables><Testables>
    <TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{test_target}" BuildableName="XampIOSTests.xctest" BlueprintName="XampIOSTests" ReferencedContainer="container:XampIOS.xcodeproj"/></TestableReference>
  </Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_target}" BuildableName="XampIOS.app" BlueprintName="XampIOS" ReferencedContainer="container:XampIOS.xcodeproj"/></BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
    <BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app_target}" BuildableName="XampIOS.app" BlueprintName="XampIOS" ReferencedContainer="container:XampIOS.xcodeproj"/></BuildableProductRunnable>
  </ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
(root / "XampIOS.xcodeproj/xcshareddata/xcschemes/XampIOS.xcscheme").write_text(scheme)
print(f"Generated XampIOS.xcodeproj with {len(sources)} Swift source files.")
