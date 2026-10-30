# XAMP for iPhone — UI MVP

原生 SwiftUI 互動介面原型。三個分頁、Liquid Glass MiniPlayer、專輯與歌曲瀏覽，以及完整播放頁。

**目前是 UI 示範，不會播放音訊。** 內建歌曲、專輯名稱、格式及封面都是示範資料；未接上桌面版音訊核心、背景播放或 DAC 輸出。

## 畫面

| 音樂庫（深色） | 播放頁 |
| --- | --- |
| <img src="docs/screenshots/library-dark.png" width="280" alt="深色音樂庫"> | <img src="docs/screenshots/now-playing-dark.png" width="280" alt="完整播放頁"> |

[淺色音樂庫](docs/screenshots/library-light.png) · [播放清單](docs/screenshots/playlists-dark.png)

## 開啟

使用 Xcode 26 或更新版本開啟 **`XampIOS.xcodeproj`**，選擇 **XampIOS** scheme 與 iPhone 模擬器，按 Run。部署目標為 iOS / iPadOS 26.0 以上。

不需要 CocoaPods、第三方 Swift 套件或 XcodeGen。Simulator 不需要 Apple Developer 簽署；若要裝到自己的 iPhone，請在 Signing & Capabilities 選擇自己的 Team。

## 可以操作的介面

- 音樂庫：專輯／歌曲切換、專輯詳情、示範播放與隨機選曲。
- 播放清單：建立清單、加入歌曲、移除清單、喜歡的歌曲。
- 搜尋：即時搜尋歌名、演出者或專輯，包含繁體中文。
- MiniPlayer：展開、示範播放／暫停、下一首。
- 完整播放頁：進度拖曳、上一首／下一首、喜歡、隨機／重複狀態、佇列排序。
- 檔案選取：開啟系統選檔介面，將選取的檔名加入本次預覽；不複製或保存音樂檔案。
- 設定：跟隨系統／淺色／深色外觀、還原示範資料。

播放狀態與進度都是介面展示；進度不會隨時間自動前進。除了外觀選擇，資料變更只保留於本次 App 執行期間。

## 命令列

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project XampIOS.xcodeproj -scheme XampIOS \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

執行模型測試時，將目的地換成已安裝的 iPhone Simulator：

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project XampIOS.xcodeproj -scheme XampIOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

新增 Swift 檔案後，可在 Xcode 加入 target，或執行 `python3 Scripts/generate_project.py` 重建專案檔。產生器保留穩定 object IDs，並建立共用 scheme。

## 驗證

Xcode 26.6／iOS 26.5 Simulator 編譯成功，7 項 Swift Testing 模型測試通過。已在 iPhone 17 模擬器確認深淺色音樂庫、中文搜尋、新增清單、加入歌曲、喜歡狀態、進度拖曳與播放佇列。

實機、最大輔助字級、減少動態效果及小尺寸裝置仍待完整驗收；橫向播放頁目前採可捲動雙欄配置，仍需進一步調整可視範圍。

## 結構

```text
XampIOS/App/          App 與共享狀態的入口
XampIOS/Models/       音樂庫、播放清單與 UI 播放狀態
XampIOS/Components/   原創示範封面與歌曲列
XampIOS/Views/        原生 SwiftUI 畫面
XampIOS/Resources/    色彩與 XAMP 品牌標誌
Tests/               搜尋、佇列與清單的模型測試
Scripts/             無相依套件的 Xcode 專案產生器
```

下一階段再建立播放器服務邊界，整合 C/C++ 解碼與 DSP、iOS 音訊工作階段、背景／鎖屏播放與 USB DAC 真機驗證。

## 設計與素材

設計參考與驗收紀錄見 [docs/UI-DESIGN.md](docs/UI-DESIGN.md)。所有示範封面由 SwiftUI Canvas 原創繪製；不含第三方專輯圖片或音樂。XAMP 標誌沿用 `billlin0904/xamp2` 的原始素材與 MIT 授權。
