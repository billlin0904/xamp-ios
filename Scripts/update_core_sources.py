from pathlib import Path
import shutil,hashlib,json,subprocess
import argparse
parser=argparse.ArgumentParser(description="Refresh the vendored core from an explicit local xamp2 checkout")
parser.add_argument('--source', required=True, type=Path)
args=parser.parse_args()
src=args.source.resolve(); dst=Path(__file__).resolve().parents[1]/'Vendor/XampCore'
if not (src/'ports/ios/CMakeLists.txt').is_file():
 raise SystemExit('The source checkout does not contain the iOS port')
old_manifest=dst/'SOURCE-MANIFEST.json'
if old_manifest.exists():
 previous=json.loads(old_manifest.read_text())
 for name,digest in previous['files'].items():
  candidate=dst/name
  if candidate.exists() and hashlib.sha256(candidate.read_bytes()).hexdigest()!=digest:
   raise SystemExit(f'Vendored file has local edits: {name}. Apply them to the shared source before refreshing.')
items=['ports/ios','src/xamp_base/include','src/xamp_metadata/include','src/xamp_stream/include/stream/ios','src/xamp_output_device/include/output_device/ios','src/xamp_player/include/player/ios','src/xamp_base/src/audioformat.cpp','src/xamp_base/src/trackinfo.cpp','src/xamp_base/src/ios','src/xamp_metadata/src/taglibmetareader.cpp','src/xamp_stream/src/ios','src/xamp_output_device/src/ios','src/xamp_player/src/ios','src/thirdparty/pcm_dsd_converter/include','src/thirdparty/pcm_dsd_converter/src','src/thirdparty/pcm_dsd_converter/LICENSE','src/thirdparty/pcm_dsd_converter/README.md','LICENSE']
for item in items:
 source=src/item
 if not source.exists(): continue
 target=dst/item; target.parent.mkdir(parents=True,exist_ok=True)
 if source.is_dir(): shutil.copytree(source,target,dirs_exist_ok=True,ignore=shutil.ignore_patterns('.vs', '.git', '__pycache__', '*.pyc'))
 else: shutil.copy2(source,target)
for source,target in [(src/'out/deps/taglib',dst/'thirdparty/taglib'),(src/'out/deps/spdlog/include',dst/'thirdparty/spdlog/include')]:
 shutil.copytree(source,target,dirs_exist_ok=True,ignore=shutil.ignore_patterns('.git','build','tests','examples','doc','bindings'))
for name in ['LICENSE','LICENSE.txt']:
 p=src/'out/deps/spdlog'/name
 if p.exists():shutil.copy2(p,dst/'thirdparty/spdlog'/name)
shutil.copytree(src/'thirdparty/opencc',dst/'thirdparty/opencc',dirs_exist_ok=True)
for dependency in ['mecab', 'mecab-ipadic']:
 shutil.copytree(src/'thirdparty'/dependency,dst/'thirdparty'/dependency,dirs_exist_ok=True)
manifest={'upstream':'https://github.com/billlin0904/xamp2','revision':subprocess.check_output(['git','rev-parse','HEAD'],cwd=src,text=True).strip(),'profile':'iOS PCM + DSD64/direct-rate DSD128 DoP: selected base, shared TagLib reader, iOS adapters, NEON/Accelerate converter','files':{str(p.relative_to(dst)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(dst.rglob('*')) if p.is_file() and p.name != 'SOURCE-MANIFEST.json'}}
(dst/'SOURCE-MANIFEST.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(len(manifest['files']),'vendored source files')
