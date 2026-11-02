#!/usr/bin/env python3
"""Build the vendored iOS PCM core for devices and Apple Silicon simulators."""
import os
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
source = root / "Vendor/XampCore"
build = root / "build/XampCore"
env = dict(os.environ)
env.setdefault("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")

def run(args):
    subprocess.run([str(arg) for arg in args], cwd=root, env=env, check=True)

run(["python3", root / "Scripts/verify_core_sources.py"])
run(["python3", root / "Scripts/build_opencc_resources.py"])
run(["python3", root / "Scripts/build_furigana_resources.py"])
for sdk in ("iphoneos", "iphonesimulator"):
    directory = build / sdk
    run(["cmake", "-S", source / "ports/ios", "-B", directory, "-G", "Ninja",
         "-DCMAKE_SYSTEM_NAME=iOS", f"-DCMAKE_OSX_SYSROOT={sdk}",
         "-DCMAKE_OSX_ARCHITECTURES=arm64", "-DCMAKE_OSX_DEPLOYMENT_TARGET=26.0",
         "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY",
         "-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY", "-DCMAKE_POLICY_VERSION_MINIMUM=3.5",
         f"-Dutf8cpp_INCLUDE_DIR={source / 'thirdparty/taglib/3rdparty/utfcpp/source'}"])
    run(["cmake", "--build", directory, "--target", "XampCore", "-j", min(os.cpu_count() or 4, 8)])
    merged = directory / "merged/libXampCore.a"
    merged.parent.mkdir(parents=True, exist_ok=True)
    libraries = [directory / f"lib{name}.a" for name in
                 ("XampCore", "xamp_player", "xamp_stream", "pcm_dsd_ios", "xamp_output_device", "xamp_metadata", "xamp_base")]
    libraries.extend(directory / name for name in ("taglib/taglib/libtag.a", "soxr/src/libsoxr.a", "libsamplerate/src/libsamplerate.a"))
    libraries.extend(directory / name for name in ("opencc/src/libopencc.a", "opencc/deps/marisa-0.3.1/libmarisa.a"))
    libraries.append(directory / "mecab/libxamp_mecab.a")
    run(["xcrun", "libtool", "-static", "-o", merged, *libraries])

output = build / "XampCore.xcframework"
temporary = build / "XampCore-next.xcframework"
if temporary.exists():
    shutil.rmtree(temporary)
run(["xcodebuild", "-create-xcframework",
     "-library", build / "iphoneos/merged/libXampCore.a", "-headers", source / "ports/ios/include",
     "-library", build / "iphonesimulator/merged/libXampCore.a", "-headers", source / "ports/ios/include",
     "-output", temporary])
if output.exists():
    shutil.rmtree(output)
temporary.rename(output)
print(f"Built {output}")
