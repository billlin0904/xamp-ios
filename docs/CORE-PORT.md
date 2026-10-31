# iOS PCM / experimental DSD64 DoP core — 0.5.0

The SwiftUI app now plays through a C++ PCM profile of XAMP. It no longer uses
AVAudioPlayer. This is the first usable migration stage, not the entire desktop
engine compiled unchanged for iOS.

## Source ownership and build

`Vendor/XampCore` is a self-contained source snapshot from the local desktop
`xamp2` checkout, including the iOS port and the third-party sources needed by
this profile. No adjacent checkout or Homebrew audio library is needed to build
the app. CMake and Ninja are host build tools; use Xcode 26 with the iOS SDK.

```sh
python3 Scripts/verify_core_sources.py
python3 Scripts/build_core.py
python3 Scripts/generate_project.py
open XampIOS.xcodeproj
```

The first command verifies every snapshot file against SHA-256 entries in
`SOURCE-MANIFEST.json`. The second builds static libraries for iOS arm64 and
Apple Silicon Simulator arm64, then packages them into
`build/XampCore/XampCore.xcframework`. C++ is optimized in both app configurations.
Intel Simulator is not included. Generated binaries remain ignored by Git.

When changing the shared source, edit the desktop checkout first, then run:

```sh
python3 Scripts/update_core_sources.py --source /path/to/xamp2
python3 Scripts/build_core.py
```

The refresh command refuses to overwrite vendor files edited independently of
their recorded snapshot. TagLib 2.1.1 and its utfcpp source, plus spdlog/fmt headers,
are vendored with their licenses. TagLib, C++, and system zlib are statically/
system linked; this profile does not bundle FFmpeg or BASS. Notices ship in the
app under Settings → 開源授權.

## Implemented module profile

| Module | Used by the iOS app | Still outside this profile |
| --- | --- | --- |
| xamp_base | Shared AudioFormat, TrackInfo, AudioBuffer and allocation helpers; iOS-specific public-API support | General desktop logging, archives, NTFS, text dictionaries, the rest of the platform layer |
| xamp_metadata | The existing TaglibMetadataReader, including tags, embedded covers and ReplayGain extraction | Tag writing, CUE scanner, archives and NTFS streams |
| xamp_stream | PcmFileStream / ExtAudioFile plus Dsd64Stream, NEON/Accelerate PCM→DSD64 conversion and seek warm-up | Desktop FFmpeg/BASS streams, EQ and native DSD file streams |
| xamp_output_device | RemoteIOOutput with separate PCM / integer DoP clients | Desktop HAL/hog mode, ASIO, WASAPI and native DSD |
| xamp_player | New PcmPlayer transport with the shared SPSC AudioBuffer; worker, prebuffer, pause, seek and EOF | The original desktop AudioPlayer state machine and DSP graph |

The iOS profile has separate CMake targets with the five module names. It is not
an implementation of the complete desktop IAudioPlayer or device-manager API.
Playlist order, favorites, repeat/shuffle and system command routing remain in
the existing Swift LibraryModel and NowPlayingController.

```text
SwiftUI / LibraryModel / MPRemoteCommandCenter
    LocalAudioPlayer + AVAudioSession (MainActor)
        Objective-C++ error/ownership boundary
            PcmPlayer → PcmFileStream → shared AudioBuffer → RemoteIOOutput
            TaglibMetadataReader → import metadata / artwork
```

The source header distinguishes iOS from macOS using TargetConditionals. The
shared TagLib reader opens sandbox-owned UTF-8 file paths read-only on iOS;
desktop archive and NTFS entry points are excluded from that profile.

## Audio behavior

- Imports validate the first decoded block and duration using the same decoder
  as playback. Damaged data encountered later stops playback and reports an error.
- The producer decodes bounded chunks into an approximately one-second queue.
  The render callback only clears/copies preallocated PCM and updates atomics;
  it does not read files, lock, allocate or call Swift.
- Transport changes stop output and join the producer before clearing the queue
  or seeking. Completion is published after the final PCM block drains.
- The session requests the source sample rate when available, then configures
  the decoder/output from the actual active AVAudioSession sample rate. Changes
  in route rate rebuild the output while preserving position. This is ordinary
  system-managed float PCM playback, with no bit-perfect claim.
- Waveforms use the same C++ decoder at 22.05 kHz in cancellable 8192-frame
  chunks off the main actor. Silent files remain silent in the waveform.
- Background audio, file protection after first unlock, remote commands,
  interruptions, unplugging and media-service reset retain their Swift handling.
  Calls/Siri require explicit resume, and route removal pauses audio.
- ReplayGain is read as metadata only; gain processing is not applied yet.

## Verification and remaining hardware checks

26 automated tests pass on both arm64 iPhone 17 / iOS 26.5 Simulator and the
connected physical iPhone 17 Pro / iOS 27.0.1. They include
the existing import, persistence, queue, remote command and interruption tests,
plus a generated stereo 24-bit/96 kHz FLAC fixture with Unicode tags, a cover and
ReplayGain. New tests inspect actual finite/nonzero stereo PCM, seek equality,
EOF, chunk limits, FLAC import/playback/waveforms, and repeated native lifecycle
changes. The fixture is a two-second synthetic tone, not commercial music.

Release iPhone build and Apple Development signing pass. Version 0.4.0 (4) was
installed and launched on the connected iPhone 17 Pro. The shared base and
metadata also rebuild successfully for macOS Release. Physical lock-screen
button interaction, long background runs, real calls/Siri and USB DAC behavior
still require manual acceptance. Automated command/interruption tests do not
replace those hardware checks. Device logs flag the inherited synchronous
AVAudioSession activation on the main actor as a potential responsiveness risk;
moving session management to an asynchronous transport is a future improvement.

## 0.5.0 opt-in DSD64 path

The source snapshot now also includes the MIT PCM→DSD converter. The build
statically merges pcm_dsd_ios and links system Accelerate; MKL is not included.
See the README section “PCM → DSD64／DoP” for setup, rate/volume requirements,
benchmarks and hardware verification limits. All input rates are converted to
44.1 kHz before DSD64, so this is not source PCM bit-perfect.

Dsd64Stream emits stereo uint16 payloads into a two-second SPSC FIFO. The
transport primes half a second before starting output. The render consumer
inserts alternating 0x05/0xFA markers, including idle frames, into signed 24-bit
high-aligned 32-bit containers. No conversion work or allocations run on the
render thread. Route, volume and interruption observers latch an atomic invalid
flag; seeking cannot clear it. A real-time underrun also fails closed. Users
must explicitly reload after errors; incompatible output never falls back.

The public XAMPCoreDSDDecoder converts without opening an output device for
payload/chunk/seek/EOF tests. Thirty-two tests pass on both Simulator and iPhone,
including PCM regression. USB format negotiation at 176.4 kHz with a 24-bit high-aligned integer
client passed on the connected wired DAC without calling play(). Its reported
system volume was 0.85, and actual playback was correctly rejected. After the
user lowered downstream volume and set system volume to 1.0, the opt-in
DSD64HardwareTests passed through LocalAudioPlayer: repeated live output, pause,
seek, resume and EOF. The user confirmed the connected FiiO KA5 showed DSD and
the test tone sounded normal on 2026-10-31. This is evidence for that setup,
not a model whitelist or proof of captured USB bit integrity. No captured-bit
or long-running thermal test has been completed. Native DSD and DSF/DFF playback remain future work.
