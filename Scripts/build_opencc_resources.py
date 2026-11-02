#!/usr/bin/env python3
"""Compile pinned OpenCC dictionaries with a host tool, never an iOS executable."""
import json
import os
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
source = root / "Vendor/XampCore/thirdparty/opencc"
build = root / "build/OpenCCHost"
resources = root / "XampIOS/Resources/OpenCC"
env = dict(os.environ)
env.setdefault("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")

def run(args):
    subprocess.run([str(a) for a in args], check=True, env=env)

run(["cmake", "-S", source, "-B", build, "-G", "Ninja",
     "-DCMAKE_BUILD_TYPE=Release", "-DBUILD_SHARED_LIBS=OFF",
     "-DBUILD_TESTING=OFF", "-DENABLE_GTEST=OFF", "-DENABLE_BENCHMARK=OFF",
     "-DBUILD_OPENCC_JIEBA_PLUGIN=OFF", "-DOPENCC_ENABLE_INSTALL=OFF"])
run(["cmake", "--build", build, "--target", "Dictionaries", "-j", min(os.cpu_count() or 4, 8)])
config = source / "data/config/s2tw.json"
data = json.loads(config.read_text())
names = set()
def visit(value):
    if isinstance(value, dict):
        if value.get("type") == "ocd2":
            names.add(value["file"])
        for child in value.values(): visit(child)
    elif isinstance(value, list):
        for child in value: visit(child)
visit(data)
resources.mkdir(parents=True, exist_ok=True)
shutil.copy2(config, resources / config.name)
for name in sorted(names):
    shutil.copy2(build / "data" / name, resources / name)
print(f"Compiled {len(names)} OpenCC dictionaries for s2tw")
