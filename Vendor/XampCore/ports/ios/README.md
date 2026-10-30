# XAMP iOS PCM profile

This standalone CMake entry point builds selected portable base/metadata code
and new iOS stream, RemoteIO output and lightweight PCM player adapters. It does
not build Qt, desktop HAL devices, FFmpeg/BASS, archive/NTFS readers, the desktop
DSP graph, or DSD output. The complete desktop IAudioPlayer interface is not yet
implemented by the mobile adapter.

The consuming app lives in the separate local `xamp-ios` checkout. Its
`Scripts/update_core_sources.py` vendors these sources and its `build_core.py`
builds device/simulator arm64 libraries and packages an XCFramework. TagLib
2.1.1, utfcpp and spdlog/fmt headers are source dependencies. Use explicit source
paths when building outside the app snapshot; do not link Homebrew macOS
binaries into an iOS target.

Example configure from the desktop checkout after its source dependencies exist:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer cmake \
  -S ports/ios -B out/build/ios-pcm -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DXAMP_TAGLIB_SOURCE_DIR="$PWD/out/deps/taglib" \
  -DXAMP_SPDLOG_INCLUDE_DIR="$PWD/out/deps/spdlog/include" \
  -Dutf8cpp_INCLUDE_DIR="$PWD/out/deps/taglib/3rdparty/utfcpp/source"
cmake --build out/build/ios-pcm
```

The app owns AVAudioSession, interruption/route handling, MPNowPlayingInfoCenter
and MPRemoteCommandCenter. Only the decoder worker touches file data during
playback. The RemoteIO callback drains a preallocated SPSC buffer without locks,
allocations or Swift calls. iOS controls the actual route rate; this float PCM
profile does not guarantee bit-perfect, exclusive, native DSD or DoP output.
