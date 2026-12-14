<p align="center">
  <img src="XampIOS/Resources/Assets.xcassets/BrandLogo.imageset/xamp-logo.png" alt="XAMP 2" width="96" height="96">
</p>

# XAMP 2 for iPhone and iPad

**一個獨立開發者，維護五個平台的免費音樂播放器，甚至自己負擔 Apple Developer 年費。**

I’m an independent developer maintaining XAMP 2, a free music player for Windows, macOS, Linux, iPhone, and iPad. I pay the annual Apple Developer Program fee myself.

[Download on the App Store](https://apps.apple.com/tw/app/xamp-2/id6829106965) · [Desktop source](https://github.com/billlin0904/xamp2) · [Build the iOS app](#開始使用) · [Report an issue](https://github.com/billlin0904/xamp-ios/issues)

XAMP 2 pairs a native SwiftUI interface with a C++ audio engine. Import local music, follow synchronized lyrics, and practice with on-device vocal separation. No account is required. The [karaoke build guide](docs/KARAOKE.md#模型建置) explains how to generate the Core ML model locally.

**Source snapshot** · This repository contains the 1.7.0 development snapshot (build 27). The App Store release has reached 1.8.0. The older submission notes below document the development process.

**版本說明** · 這裡公開的是 1.7.0（build 27）的開發原始碼。App Store 已發布 1.8.0，包含 NAS 播放、離線歌詞翻譯等後續功能。若要直接使用，請從上方連結免費下載。

XAMP 原始碼採用 [MIT 授權](LICENSE)。第三方元件及字型保留各自的授權，詳見 [Core Licenses](XampIOS/Resources/Core-Licenses.txt) 與 [Fonts](XampIOS/Resources/Fonts)。本專案的程式碼授權不涵蓋歡迎音效、商標或第三方媒體素材。

<details>
<summary>1.7.0 開發與送審紀錄</summary>

2026 年 11 月 3 日提交 build 27 時，狀態為等待審查。[當時的送審紀錄](AppStore/README.md)

1.7.0 (27)：歌唱模式新增日文漢字假名注音，沿用桌面 MeCab／IPADIC 讀音方式，以 iOS Core Text 排版並配合逐字掃色。字典內建、完全離線；歌詞選項可切換「顯示假名」。114 項模擬器測試通過。[操作與建置](docs/KARAOKE.md)。

1.7.0 (26)：歌唱模式改為日 K 風格雙行大字，固定上下兩行交替，逐字由白色掃成紫色，提前預覽下一句。長句僅依真實字詞時間切分；逐行歌詞不製造假的逐字時間，普通歌詞頁保持原樣。110 項模擬器測試通過。[操作與驗證](docs/KARAOKE.md)。

1.7.0 (25)：歌詞頁的麥克風圖示改為獨立「歌唱模式」入口。進入不自動製作伴奏或收音；「開始練唱」與「開始錄音」分開，錄音清單與歌唱設定各有入口，返回恢復一般歌詞與原播放方式。106 項模擬器測試通過。[操作與驗證](docs/KARAOKE.md)。

1.7.0 (24)：卡拉 OK 新增麥克風收音、可選耳機耳返、開始／停止錄音、歌聲與伴奏混音、M4A 本機儲存、試聽與分享。第一次由系統要求麥克風權限，暫停／切歌／離開 App 會結束並儲存。[操作與驗證](docs/KARAOKE.md)。

1.7.0 (23)：新增裝置端伴奏製作、原唱音量滑桿，以及原生逐字掃色。支援離線快取與播放／暫停／定位；麥克風收音與錄音留待後續。[使用與模型建置](docs/KARAOKE.md)。

1.7.0 (22)：iPad 放大封面，右側歌曲資訊、波形與播放控制集中置中；歌詞模式改為左側封面／控制、右側歌詞。窄視窗維持單欄閱讀。詳見 [iPad 版面與預覽](docs/IPAD-PLAYER.md)。

1.7.0 (21)：新增原取樣率 PCM → DSD128／DoP，96 kHz 直接送入共用調變器，輸出 6.144 MHz DSD／384 kHz DoP；不經獨立 PCM 重採樣。詳見 [DSD128 說明](docs/DSD128-DIRECT.md)。

1.7.0 (17)：完整播放／歌詞頁隱藏導覽，下拉收合返回來源分頁。歌詞查詢預設自動逐字優先，已唱到的字以紫色高亮；網易增加 YRC 解析，沿用酷狗 KRC。新版流程與本輪來源連線限制見 docs/ONLINE-LYRICS.md。

</details>

![Monochrome 播放頁](docs/screenshots/monochrome-player-light.png)

## 開始使用

首次建置前，另依 [模型建置說明](docs/KARAOKE.md#模型建置) 產生內建 Core ML 模型；模型二進位不加入 Git。

1. 安裝 CMake、Ninja 後，先執行 `python3 Scripts/build_core.py` 產生核心 XCFramework，再用 Xcode 26 或更新版本開啟 `XampIOS.xcodeproj`，選擇 XampIOS scheme 與 iPhone Simulator，按 Run。
2. 點 Home 播放頁更多選單中的「匯入音樂」、Library 的「＋」，或空音樂庫的「匯入音樂」。可從「檔案」多選音樂；雲端提供者須能讀取或下載檔案。
3. 從 Library 開啟專輯，點歌曲或 Play 播放；點深色 MiniPlayer 或 Home 可開啟完整播放頁。

Simulator 不需要 Developer 簽署。裝到自己的 iPhone 時，在 Signing & Capabilities 選擇自己的 Team。專案無第三方 Swift 套件、CocoaPods 或 XcodeGen 相依；C++ 核心與 TagLib 原始碼保存在 `Vendor/XampCore`。目前提供 iPhone arm64 與 Apple Silicon Simulator arm64，詳見 [核心移植說明](docs/CORE-PORT.md)。

文字大小預設使用「設計標準」，維持參考版面比例；需要依 iPhone 的大字級顯示時，在 XAMP「設定 → 文字大小」選「跟隨系統」。兩者都不更動全系統設定。

## 已完成

- 音樂複製至 App 的 Application Support/XAMP/Music，重新開啟後會載入音樂庫。
- 讀取歌曲標題、演出者、專輯與時長；沒有標籤時使用檔名與預設欄位。優先讀取音樂內嵌封面，沒有圖片時使用原創黑白預設圖案。
- C++ PcmPlayer／AudioToolbox 解碼／RemoteIO 實際播放、暫停、上一首／下一首、拖曳定位；MiniPlayer 與完整播放頁共用真實狀態。
- 播完接續下一首，清單最後一首結束後停止；手動切歌可循環。支援隨機切歌與單曲重複。
- 播放清單、喜歡的歌曲保存為原子寫入的 JSON 索引。匯入採 UUID 檔名，不以外部路徑作長期存取。
- 逐檔驗證格式，部分匯入失敗會列出檔名；無法寫入索引時回復匯入並清理新副本。
- 音訊中斷與耳機拔除時暫停，媒體服務重設時提示重新播放。
- 背景與鎖定播放：啟用 audio 背景模式；鎖定畫面／控制中心提供歌曲、演出者、專輯、封面、時長與進度。
- 系統播放／暫停、上一首／下一首、進度定位與 App 共用同一播放狀態；只有一首歌時停用系統切歌控制。
- 在「檔案」與 Finder 檔案分享可存取 XAMP Documents；播放用副本保存在 App 私有資料區。
- 已建立索引的 App Documents 音樂可直接播放，避免大型資料夾再佔一份空間；限制相對路徑並拒絕跳出文件範圍的連結。移動或刪除該文件會讓這些索引失效。
- 歌詞以 source-built OpenCC 1.4.2／s2tw 在本機顯示為台灣繁體。整句轉換後保留逐字時間、來源與日文原文；磁碟仍保存原始歌詞。
- Monochrome UI：Inter 字體、黑白灰介面、方形封面、黑色圓形播放鍵、四分頁與深色 MiniPlayer。
- 實際音樂檔的黑白可定位波形；讀取失敗時使用原生 Slider。

匯入會建立副本；重複匯入目前會形成獨立歌曲。移除 App 會移除 App 內的音樂副本，請自行保留原始音樂。

## 目前範圍

格式支援取決於 iOS 原生解碼器，受保護或損壞的音訊會被拒絕。已用無聲 WAV 進行自動化播放測試，並在 iPhone 17 Simulator 透過系統選檔器匯入 XAMP.mp3，確認真實播放進度、暫停與定位至 1:44。已實作實驗性 PCM → DSD64／DoP 與可選 SoXR、r8brain、libsamplerate 的重採樣；詳見下方。尚未實作 EQ、bit-perfect 保證與 App 內刪歌。USB DAC、實際來電／Siri、耳機按鍵與長時間背景播放仍需真機驗收。

背景播放使用正常音訊背景權限，沒有靜音保活。暫停後 App 可由系統掛起；從鎖定畫面按播放會恢復音訊。中斷後採手動恢復，避免來電／Siri 結束時意外出聲。使用者強制結束 App 或重新開機後，須重新開啟 App 選曲。音樂副本採首次解鎖後可讀的加密保護等級，以便鎖定後切到下一首；重開機後仍須先解鎖一次。

舊 UI 預覽截圖保存在 `docs/screenshots/`，不代表目前空音樂庫或輸出狀態。設計規範見 [MASTER.md](design-system/xamp-ios/MASTER.md)，驗收紀錄見 [docs/UI-DESIGN.md](docs/UI-DESIGN.md)。

## 編譯與測試

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project XampIOS.xcodeproj -scheme XampIOS \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES build
```

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project XampIOS.xcodeproj -scheme XampIOS \
  -destination 'platform=iOS Simulator,name=iPhone 17,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

測試使用暫存目錄與無聲 PCM WAV，驗證匯入後刪除來源仍能播放、索引重載、播放／暫停／定位、接續與重複、損壞檔案、越界路徑、儲存回復與背景執行緒中斷通知。範例音樂庫只用於 Preview 與單元測試。

2026-10-31：13 項測試通過，最新 Simulator 編譯成功。實測 MP3 副本與來源 SHA-256 相同，索引時長 209.27 秒。測試音樂只留在本機模擬器，未加入 repo。

背景控制階段共 18 項測試通過，涵蓋遠端播放／暫停／定位／切歌／停止、中斷、服務重設、解碼失敗與失敗播放清除系統資訊，以及 MediaPlayer 在背景執行緒呼叫封面與控制 handler 的回歸驗證。測試與 Preview 預設不註冊系統遠端控制；App 的正式入口會啟用。

手動測試系統播放器時使用上述 ad hoc Simulator 簽章，不需要開發者憑證；完全停用簽章會缺少系統識別 App 所需的 application-identifier。iPhone 17／iOS 26.5 Simulator 已確認 MP3 播放、切到主畫面與鎖定後返回仍在播放，MediaRemote 收到正確 App ID、歌曲、封面、進度及可用指令。但該模擬器仍將系統播放狀態判定為 Paused，未呈現鎖定控制卡片，因此鎖定畫面按鈕的完整操作仍須真機驗收，不能以單元測試當成這項驗收完成。

背景返回後進度已前進至 2:19，並手動暫停於 2:26：[驗收截圖](docs/screenshots/background-return-playback.png)。

霧白唱片 UI 階段：19 項測試通過，新增檔案波形讀取／靜音與無效檔案驗證。iPhone 17 與 375pt iPhone SE Simulator 已檢查一般字級，SE 直向／橫向播放控制完整可見；實際點按波形從播放開頭定位到 1:45。最大輔助字級已檢查文字換行，但完整捲動／VoiceOver 流程、減少動態效果與 iPad 仍須進一步人工驗收。新版已以現有開發憑證安裝並啟動於已連接的 iPhone 17 Pro；真機鎖定控制仍未完成驗收。

新增 Swift 檔案後，可在 Xcode 加入 target，或執行 `python3 Scripts/generate_project.py` 重建專案檔。`XampIOS/Resources/Info.plist` 是檔案分享設定的明確來源。

## XAMP Core 0.4.0

已接上五個模組的 iOS PCM 建置 profile：沿用 AudioFormat、TrackInfo、AudioBuffer 與 TaglibMetadataReader，並新增 iOS 解碼、RemoteIO 輸出及輕量播放器後端。匯入、封面、波形、播放與既有系統遠端控制已整合。

26 項測試在模擬器及 iPhone 17 Pro 真機全部通過，涵蓋 24-bit／96 kHz FLAC 的 Unicode 標籤、ReplayGain、封面、實際 PCM 樣本、seek／EOF 及原生生命週期。Release 0.4.0 (4) 已完成開發簽署並安裝、啟動於 iPhone。實際鎖屏按鈕、長時間背景播放、USB DAC 仍待人工驗收。

桌面版完整播放器、DSP、FFmpeg／BASS、CUE、NTFS 與原生 DSD 檔案播放尚未全部移植；預設使用 iOS 系統解碼器與浮點 PCM 輸出，0.5.0 新增實驗性 PCM → DSD64／DoP 輸出，未宣稱 bit-perfect。建置與後續移植範圍見 [CORE-PORT.md](docs/CORE-PORT.md)。

0.4.2：移除 0.4.1 輸出時額外加入的白色／深色底圖，改用原生 `XampGlass.icon` 分層圖示。原始品牌 PNG 保持透明且未修改；`xcrun swift Scripts/generate_app_icon.swift` 只匯出 1024px RGBA 透明前景。iOS 主畫面的「預設」外觀仍會提供系統圖示表面；要讓桌布透出，使用「長按主畫面空白處 → 編輯 → 自訂 → 透明」，這會套用到所有 App 圖示。此更新不更動手機的全域外觀。

## 0.5.1：設定分頁、純黑主題與首次啟動音效

- 底部導覽保留 Home／Search／Library／Hotlist，新增第 5 個 Settings；設定不再藏在上方按鈕或播放選單。
- 設定 → 外觀模式可選黑色；畫布與導覽使用純黑，卡片使用深灰，文字與播放控制保持清楚對比。既有淺色與跟隨系統選項保留。
- App 內建使用者提供的 XAMP.mp3 前 10 秒，首次前景啟動播放一次，之後啟動不重播。可點「略過」；開始播放歌曲、離開 App 或音訊中斷會停止。音效使用獨立 PCM／ambient 播放，不受 DoP 偏好限制，也不更動硬體音量。
- 歡迎片段本身僅含 10 秒音訊（約 241 KB），另有 10 秒截止時間。完整個人音樂檔不隨程式打包。
- 新增片段長度、首次播放持久化、截止／略過與歌曲接管測試。一般測試明確選 PCM，避免受到真機使用者的 DoP 設定與 DAC 是否連接影響；不會改寫使用者的輸出偏好。

## PCM → DSD64／DoP（0.5.0，實驗性）

設定 → 音訊輸出，確認外接 DAC 支援 DSD64 DoP 後，選擇「PCM → DSD64」。沒有品牌或型號白名單。預設仍為 PCM；切換模式會停止播放，下一次按播放重新載入。

- 輸入使用現有 ExtAudioFile 解碼器；所有來源先轉為 44.1 kHz 雙聲道 float PCM，再以桌面版轉換器的原版 FIR、15 階調變器、0.5 headroom 與 dither 轉為 2.8224 MHz DSD64。
- Apple Accelerate 雙精度 FFT 與 arm64 NEON 開啟。DoP 176.4 kHz／24-bit 放在 left-aligned signed 32-bit container，經獨立整數 FIFO 送至 RemoteIO；不通過 App 的 PCM float FIFO 或音量／EQ。
- 只接受實際連接的有線雙聲道路徑、實際 176.4 kHz rate 與系統音量 100%。部分 USB DAC 由 iOS 回報為 Headphones／LineOut，同樣接受檢查；不依裝置名稱或 UID 判斷。先降低 DAC／擴大機音量，再調整手機音量；聆聽音量從 DAC 控制。喇叭、藍牙、AirPlay、錯誤 rate 或音量會拒絕啟動。
- 裝置、系統音量、音訊中斷會在原生邊界使 DoP 失效；緩衝不足也會停止並要求重新載入。不會自動降級成 PCM 或宣稱 DAC 已鎖定 DSD。DSD idle frames 保持 marker 連續交替。
- Seek 重置轉換器，從目標前最多 4096 個 44.1 kHz PCM frames 預熱；暫停、背景播放與鎖定控制使用現有 transport。

模擬器與 iPhone 的 32 項測試通過，涵蓋 96 kHz FLAC → DSD64 的 DoP 標記／長度、分塊一致性、seek／EOF、路徑檢查及 PCM 回歸。iPhone 17 Pro 轉換 2 秒合成音訊約需 0.37～0.41 秒（含 create／flush，約 4.8～5.4× 即時），不等同長時間熱穩定播放測試。另有 1 項明確啟用才執行的 DoP 硬體播放測試；一般測試不會傳送 DoP 聲音。

**USB 能接受 PCM rate 不代表 DAC 能解碼 DoP；iOS 沒有 App 可查詢的通用 DoP 能力旗標。** 此路徑仍經 iOS 系統音訊堆疊，不能以 client format 成功推論端到端逐 bit 正確。須透過實體 DAC 的 DSD 指示及實際輸出驗收；已在 iPhone 17 Pro／iOS 27.0.1 接上的 FiiO KA5 完成 176.4 kHz／24-bit integer client 協商；85% 系統音量會正確拒絕，100% 時可播放。2026-10-31 的獨立真機測試通過約 10 秒重播輸出、暫停、seek 與 EOF；使用者確認 DAC 顯示 DSD 且聲音正常。這是目前這組硬體的實測，不構成型號白名單，也未完成 USB 位元擷取驗證。以上為 DSD64 的歷史實測。1.7.0 (21) 另加入原取樣率 DSD128 DoP，詳見 [DSD128 說明](docs/DSD128-DIRECT.md)；Native DSD、DSD256 以上及原生 DSF／DFF 播放尚未開啟。

協定：[DoP Open Standard v1.1](https://dsd-guide.com/dop-open-standard)。輸出偏好與實際值的區別：[Apple QA1631](https://developer.apple.com/library/archive/qa/qa1631/_index.html)。

## 結構

- `XampIOS/Audio/LocalAudioPlayer.swift`：播放與系統音訊通知。
- `XampIOS/Audio/NowPlayingController.swift`：鎖定畫面資訊、封面與系統遠端控制。
- `XampIOS/Models/MusicLibraryStore.swift`：協調檔案存取、複製、驗證與索引。
- `XampIOS/Models/LibraryModel.swift`：播放佇列與介面共享狀態。
- `XampIOS/Components/`、`XampIOS/Views/`：原生 SwiftUI 介面。

預設封面為 SwiftUI Canvas 原創圖案；XAMP 標誌沿用 billlin0904/xamp2 的原始素材與 MIT 授權。商業音樂檔不會加入 Git；`Tests/Fixtures` 只保存自行產生的兩秒 FLAC 測試訊號。

Monochrome 階段：21 項測試通過，包含 Inter 字體打包註冊與無封面時不中斷播放。實際 XAMP.mp3 已成功讀到內嵌封面；介面保留歌曲圖片的原色。字體來自 [Inter 官方 v4.1](https://github.com/rsms/inter/releases/tag/v4.1)，授權隨 App 保留於 `XampIOS/Resources/Fonts/Inter-LICENSE.txt`。

0.3.1：22 項測試通過。新增 SwiftUI 真實渲染尺寸回歸測試，驗證系統 Large／xxxLarge／最大輔助字級下「設計標準」尺寸一致，「跟隨系統」仍會放大。Simulator 保持 xxxLarge 時，播放頁、Hotlist 與分頁列已實際確認恢復標準字級；已將修正版安裝到 iPhone 17 Pro。

## 0.6.0：本機尋找與歌詞

新增常駐本機搜尋（歌名、演出者、專輯、檔名及格式），可選範圍與多關鍵字。從「＋ → 尋找資料夾中的音樂」預覽並勾選遞迴掃描的歌曲，完全相同檔案自動略過，同名 LRC 一起複製。播放頁文字泡泡圖示開啟逐行／逐字 LRC 卡拉 OK 顯示，也能手動匯入 TXT 或 LRC；點歌詞跳轉，手動瀏覽後可恢復跟隨。播放頁與歌詞模式加入真正專輯封面的半透明模糊背景，配合黑／白主題與輔助使用設定。

格式、操作與功能界限見 [本機音樂與歌詞](docs/LOCAL-MUSIC-LYRICS.md)。這是下一版開發功能；已送審的 0.5.1 (8) 保留原提交狀態。

## 0.6.1：網路歌詞與較大字級

播放頁加入網易（163）／酷狗／LRCLIB 的手動搜尋、版本預覽與套用，歌詞含來源資訊並可離線顯示；酷狗支援 KRC 逐字解析，來源暫時無結果時可切換。歌詞增為 32 pt，播放器歌名與演出者也放大。[操作、驗證與目前來源限制](docs/ONLINE-LYRICS.md)。

## 0.6.3：播放器版面與系統封面

鎖定封面改由播放模型更新，背景切歌不依賴畫面。長專輯名稱省略並可點開全文，演出者移除虛線。封面主色背景延伸狀態列，直向進度／播放控制固定在導覽列上方，封面依文字空間調整。[驗證與實機紀錄](docs/PLAYER-POLISH.md)。

## 0.7.0 重採樣與歌詞手勢

「設定 → 重採樣」可選 Apple 系統、SoXR、r8brain、libsamplerate。三個開源引擎有省電／均衡／最高品質，SoXR 可選線性／最小相位。PCM 目標取樣率提供自動及 44.1–384 kHz；實際輸出受裝置限制，播放路徑會顯示協商結果。DSD64 沿用選定的引擎、品質，自動將前級固定為 44.1 kHz，DoP 保持 176.4 kHz。更改後按播放套用。詳見 [重採樣實作](docs/RESAMPLING.md)。

在封面區向右滑進入歌詞，在歌詞區向左滑回封面；保留標頭圖示操作，不占用波形拖曳。

## 1.7.0 可調整視窗版面

播放頁、導覽依可用視窗空間重新排版，寬視窗採側邊導覽／雙欄播放器，短視窗縮減導覽高度並固定播放控制。保留窄直向樣式與歌詞模式。這是 iPhone Duo 的版面預備工作；目前本機只有 Xcode 26.6，尚未以 Duo 所需 Xcode 27.1／SDK 27.1 重新建置及做原生摺疊驗證。詳見 [Duo 適配狀態](docs/IPHONE-DUO.md)。
