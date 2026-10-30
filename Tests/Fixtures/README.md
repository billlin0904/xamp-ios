`tagged-24bit-96k.flac` is a generated two-second, 440 Hz stereo tone at 96 kHz
with 24 valid bits, Unicode tags and ReplayGain -3.25 dB. Its embedded cover is
the project's MIT-licensed XAMP logo. It contains no commercial recording.

Recreate from the repository root with FFmpeg (needed only for fixture creation):

```sh
ffmpeg -y -f lavfi -i 'sine=frequency=440:sample_rate=96000:duration=2' \
  -i XampIOS/Resources/Assets.xcassets/BrandLogo.imageset/xamp-logo.png \
  -map 0:a -map 1:v -ac 2 -c:a flac -sample_fmt s32 -bits_per_raw_sample 24 \
  -c:v copy -disposition:v attached_pic -metadata title='測試の音樂' \
  -metadata artist='XAMP 測試' -metadata album='PCM Core 驗證' \
  -metadata REPLAYGAIN_TRACK_GAIN='-3.25 dB' Tests/Fixtures/tagged-24bit-96k.flac
```
