# iPhone Duo 版面預備適配 — 1.7.0 (16)

## 已完成

依目前視窗的可用大小排版，不以 UIDevice 方向、UIScreen.main 尺寸、機種名稱或 iPad idiom 判斷。Root 與 NowPlaying 均在 GeometryReader 更新時重算。

- 可用寬度至少 760 pt、可用高度至少 500 pt 使用 88 pt 右側導覽；其他情況使用底部五分頁，高度不足 500 pt 時縮減導覽間距。
- 播放內容可用寬度至少 600 pt、高度至少 240 pt，且非輔助字級時使用雙欄；大直向視窗也可雙欄，窄橫向不強制雙欄。
- 封面依容器寬高縮放，寬畫面上限由 240 增至 380 pt。短橫向使用較緊湊的歌曲資料，播放／進度固定於右欄底部，長資料可獨立捲動。
- 導覽的軸線切換不另建 LibraryModel 或音訊播放器。保留目前歌曲、播放路徑偏好、封面／歌詞切換偏好；沒有在尺寸變更時重新載入音訊的程式碼。
- 空音樂庫頁可捲動，短視窗仍可操作匯入；底部導覽與安全區使用原主題底色。
- 保留 Inter、黑白主題、封面主色背景、大字級以及原有歌詞手勢與標頭按鈕。

版本已依使用者要求設為 1.7.0 (16)，尚未提交 App Store。

## 已驗證

68 項測試、13 suites 通過。新增可用空間與排版選擇、封面／控制欄不超出可用空間、輔助字級使用單欄的檢查。Simulator／Release device build 成功。

iPhone 17 Pro 模擬器確認直向、短橫向、長歌名／日文演出者：原本橫向播放鍵被導覽切到，改為固定控制區後完整可見。修正後截圖：`docs/screenshots/adaptive-player-landscape-170.png`。

另用 iPad Pro 13-inch 模擬器驗證寬視窗的側邊導覽、雙欄、歌詞模式及方向變更；此項是寬視窗測試，不是 Duo 摺疊／多姿態驗收。

## 原生 Duo 驗證尚未完成

Apple 的準備指南指出：SDK 26 建置在 Duo 內螢幕仍以相容模式執行；SDK 27.1 才具備完整滿版與側邊系統列行為。正式建置須在 Xcode 27.1 以上，並以 Duo simulator／Device Hub 檢查展開、闔上、橫直向、多姿態及連續播放狀態。

本機實際環境是 macOS 26.5.1、Xcode 26.6、iOS Simulator 26.5；沒有 Duo device type。Apple 的 Xcode 27.1 系統需求為 macOS 26.6 以上。已讀取 softwareupdate catalog，目前僅回報附加內容、影片格式與 Safari 更新，沒有本輪可直接安裝的 macOS 26.6。

因此目前只完成版面預備適配，沒有宣稱原生 Duo 已支援／已通過摺疊驗證，沒有產生冒充 Duo 的 App Store 截圖，也沒有提交待審版本。需先處理 macOS／Xcode 升級，再重新建置與驗證；系統升級與重新啟動須先取得使用者同意。

官方來源（2026-11-01 查閱）：

- https://developer.apple.com/iphone-duo/prepare/
- https://developer.apple.com/xcode/system-requirements
- https://www.apple.com/iphone-duo/specs/
