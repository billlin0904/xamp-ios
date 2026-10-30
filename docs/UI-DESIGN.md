# XAMP iPhone UI MVP

本版實作原生 SwiftUI 介面，以本機音樂收藏為中心。音訊引擎尚未連接，示範資料與無音訊狀態在介面中明確標示。

## 導覽

- 原生 TabView：音樂庫、播放清單、搜尋，三個分頁都保留名稱與 SF Symbols。
- 原生 tabViewBottomAccessory：MiniPlayer 常駐在分頁列上方；首版維持固定導覽結構。
- 專輯及清單使用 NavigationStack 推進；完整播放、設定、佇列使用原生 sheet。
- 「＋」是目前畫面的工具列動作，不作為頂層分頁。

## 視覺與可讀性

- 系統深淺色背景與 SF 字體；薄荷綠為深色強調色，淺色模式使用較深的綠色維持對比。
- Liquid Glass 由原生導覽元件提供，音樂內容維持清楚底色。
- 主文字使用 body、次要資訊使用 subheadline。支援 Dynamic Type，放大文字時專輯格增加最小寬度，播放頁可捲動。
- 主要觸控範圍至少 44pt；小型播放圖示有獨立的命名與完整 hit target。
- 封面是靜態原創圖形，沒有自動旋轉、音波或假頻譜。系統轉場跟隨減少動態效果設定。

## 資料與功能邊界

- 範例格式是示範歌曲的描述，不表示實際裝置輸出。
- 檔案選取僅取檔名，無檔案複製、長期權限保存或解碼。
- 清單與喜歡的歌曲是記憶體狀態；外觀偏好儲存在本機 UserDefaults。
- 播放控制只更新 UI。背景音訊、AirPlay、DAC、EQ、黑膠及 DSD 未納入這一版。

## 參考

- [Apple HIG：Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars)
- [Apple HIG：Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Apple HIG：Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- [Doppler 官方介面](https://brushedtype.co/doppler/features/)

原生介面使用本機 Xcode 26.6／iOS 26.5 SDK 編譯，最低部署版本為 iOS 26.0。

## 驗收紀錄（2026-10-30）

- Xcode 26.6／iOS 26.5 SDK：Simulator Debug 編譯成功。
- Swift Testing：搜尋、佇列切換、清單命名、加入去重、下一首插入、喜歡、重設，共 7 項測試通過。
- iPhone 17：深淺色音樂庫、播放頁、佇列、中文搜尋、建立清單及加入歌曲已操作確認。進度拖曳後時間標籤為 2:04；喜歡圖示與清單歌曲數會同步更新。
- 橫向播放頁已確認切換為雙欄；內容可捲動，初始可視範圍仍有待優化。
- 尚待完整驗收：最大 Dynamic Type、Reduce Motion、較小 iPhone／iPad 與真機。未進行任何音訊或 DAC 測試。

截圖位於 `docs/screenshots/`。目前依使用者選擇保留本機版本，尚未推送至 GitHub。
