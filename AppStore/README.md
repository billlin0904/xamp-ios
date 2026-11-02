# App Store submission

XAMP 2 version 1.7.0 (27) was submitted to Apple on 2026-11-03 at 01:39 (Asia/Taipei). App Store Connect shows **Waiting for Review**. This is a submission record, not approval or public availability.

- Apple App ID: 6829106965
- Bundle ID: com.billlin0904.xamp.ios
- Submission ID: adfb0b83-705a-4bf0-ab62-ec54528d11a9
- Free, public distribution on iPhone and iPad; automatic release after approval. iOS-on-Mac and Vision Pro distribution are disabled for this release.
- Primary language: Traditional Chinese; primary category: Music; age rating: 4+.
- Privacy label: no data collected; no tracking. The app includes an offline privacy policy and PrivacyInfo.xcprivacy. System backups, user-selected file providers, external support sites and OS Now Playing services follow their respective settings and policies.
- Privacy policy: https://billlin0904.github.io/xamp2/ios-privacy.html
- Original synthetic review audio: https://billlin0904.github.io/xamp2/assets/ios-demo.flac

`zh-Hant/` and `review-notes.txt` contain the submitted text. `screenshots/1.7.0/` contains the submitted authentic Simulator captures converted to opaque JPEG: iPhone 1206 x 2622 and iPad 13-inch landscape 2752 x 2064. The iPhone player and singing screenshots were captured from the current build; the iPad captures show the same player layout and current furigana stage. Authored lyric fixtures illustrate timed lyrics; they are not presented as commercial-song lyrics. No third-party commercial music is included in these assets. The owner confirmed distribution rights for the bundled XAMP welcome audio.

Signing files, archives, exported IPAs, upload logs, review-contact details and the submission screenshot are intentionally kept out of Git. Build/upload artifacts are under ignored `build/AppStore/`.

Before a future submission, update the metadata and screenshots for the actual release, run the existing regression suite and make a signed Release archive. Successful upload alone does not mean App Review submission; verify the submission state in App Store Connect.

## 1.7.0 replacement submission

The previous 0.5.1 (8) submission was withdrawn before replacing its build. Apple processed uploaded build 27 and App Store Connect confirmed **Waiting for Review** for 1.7.0 (27). This is not approval or public release. Source commit: `921827aa98793ec94ca269a2b9d041f500932368`; 114 simulator tests passed before archiving. The signed archive and upload logs remain under ignored local build paths. Browser authentication and Xcode upload authentication are separate; Xcode reauthentication restored automatic signing and upload.

The public privacy policy now describes explicit third-party lyrics searches and local accompaniment/recording. Store metadata and review notes include import, lyrics, singing, recording, iPad layouts, resampling and DSD128 limitations. `history/0.5.1-build8.json` preserves the former submission record.
