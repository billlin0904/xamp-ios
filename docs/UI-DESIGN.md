# XAMP iPhone UI MVP

本文件保留 UI 原型的設計歷程。2026-10-31 已接上本機音樂匯入與真實播放，目前狀態與操作方式以 README 為準；下方早期 UI 預覽說明屬歷史紀錄。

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

## UI/UX 第二版

使用 ui-ux-pro-max 重新檢視整體層次，決策與語意色記錄於 `design-system/xamp-ios/MASTER.md`。

- 新增「接著聽」，縮短開啟目前歌曲播放頁的路徑。
- 內容表面採霧白／墨綠，原生 Glass 保留在導覽與 MiniPlayer；同層資訊使用一致字級與間距。
- 原創封面改為波紋、唱片環、潮線、光柱與條帶，降低整頁重複的大號數字。
- 直向封面依可用高度縮放；橫向封面與控制頂端對齊，已確認播放按鈕、進度與封面可同時看見。
- 輔助字級下首頁單欄、隱藏小封面、品牌與預覽標籤改縱向；歌曲列取消固定行數。播放圖示限制最大視覺字級，保留完整輔助標籤與點擊範圍。
- 已在 iPhone 17 Simulator 檢查深淺色、輔助大字級與橫向版面；新版再次編譯成功。未修改模型邏輯，沿用首版測試。
- 尚待完整驗收：375pt、iPad、真機、Reduce Motion 系統轉場，以及各頁大字級流程。
- 依語意色 RGB 計算，SecondaryText 對 Canvas／Surface：淺色 5.69／6.07:1，深色 8.47／7.63:1。此數值適用於實色表面，Glass 合成效果以模擬器畫面另行檢視。

## 清單、搜尋與小螢幕收尾

- 專輯與清單共用摘要、播放操作與歌曲表面；清單封面會拼貼歌曲封面。
- 點播放示範會開啟完整播放頁，隨機播放會同步隨機狀態。
- 搜尋增加專輯入口；無結果時提供清除搜尋，已實際驗證可返回探索。
- iPhone SE（3rd generation）／iOS 26.5／375pt：音樂庫、清單詳情、專輯詳情與清單播放已實測。輔助大字級下摘要改縱向、播放按鈕改成上下排列；歌曲列省略裝飾封面與時間，保留完整歌曲文字。已驗證輔助捲動可到達按鈕。
- 修正 OnAccent 色彩資產整數字串的解析問題；色彩元件統一使用小數格式。MiniPlayer 明確繼承 App 主題，避免內容下方封面改變玻璃環境時文字顏色不一致。
- iPhone 17 深色清單與搜尋已檢查。最新 Simulator 編譯成功，專案檔與空白字元檢查通過。本輪無音訊核心或模型變更，未新增或重跑模型測試。
- 375pt 一般字級截圖、大字級截圖與深色截圖均位於 `docs/screenshots/`。測試用模擬器名稱為 `XAMP UI QA iPhone SE`。
- 尚待完整驗收：iPad、真機、Reduce Motion 系統轉場及所有組合流程。

## 本機播放 MVP（2026-10-31）

- App 預設使用空的真實音樂庫，不再載入示範歌。範例保留於 Preview／測試。
- 原生選檔器可多選音樂，匯入複製後驗證解碼並讀取標籤；索引、清單與喜歡的歌曲永久保存於 App 資料區。
- MiniPlayer、歌曲列、專輯／清單播放與完整播放頁改接 AVAudioPlayer。進度由播放器回報，Slider 會真正定位；支援播完接續、隨機及單曲重複。
- 中斷、拔除耳機與媒體服務重設透過 MainActor 更新狀態；未自動恢復中斷播放，避免意外出聲。
- 13 項自動化測試通過。實際在 iPhone 17／iOS 26.5 的選檔器匯入 XAMP.mp3，確認副本雜湊相符、播放進度從 0:00 前進至 0:20、暫停與定位至 1:44。
- 明確 Info.plist 啟用檔案分享；空音樂庫不顯示空白 MiniPlayer。完整播放頁可顯示播放錯誤提示。
- 尚待：真機、背景／鎖屏播放控制、USB DAC／DSD、專輯內嵌封面與刪歌管理。本版沒有宣稱 bit-perfect 或 DSD 輸出。

## 背景播放與系統控制（2026-10-31）

- Info.plist 啟用 audio 背景模式，AVAudioSession 使用 playback；離開 App 不暫停，沒有靜音保活。
- NowPlayingController 發布歌曲、演出者、專輯、預設封面、時長、進度與佇列索引。播放／暫停／定位／切歌透過同一 LibraryModel 操作；單首佇列停用系統切歌。
- 播放狀態改變時更新系統資訊，平常由系統依播放速率推算進度。返回前景重新同步。
- MediaPlayer 的封面及遠端 handler 使用 nonisolated 工廠建立，避免 Swift 6 在系統背景佇列觸發主執行緒斷言。所有播放操作仍回到 MainActor。
- 18 項測試通過；實測背景／鎖定後返回進度 2:19，手動暫停於 2:26，截圖為 `docs/screenshots/background-return-playback.png`。
- App 內音樂副本採 completeUntilFirstUserAuthentication，使首次解鎖後能在鎖定狀態載入下一首；檔案保護仍須真機確認。
- iPhone 17／iOS 26.5 Simulator 實際 MP3 切到主畫面、鎖定後返回仍在播放；系統日誌確認收到正確 App ID 與歌曲、封面、進度及指令。模擬器仍推斷為 Paused，沒有鎖定控制卡片，鎖定按鈕與控制中心完整操作列為真機驗收項目。
- 真機尚待：長時間背景、鎖定後接續歌曲、來電／Siri、耳機拔除及按鍵。USB DAC／DSD、內嵌封面與刪歌管理不在本次範圍。

## 真機安裝（2026-10-31）

- 已使用現有 Apple Development 憑證與 Team UMB3DDDXGA，編譯 Debug iphoneos 版本並成功安裝至已配對的 iPhone 17 Pro／iOS 27.0.1。
- 已核對簽章 application-identifier 與 audio 背景模式。透過 devicectl 啟動成功，沒有附加偵錯器，避免影響背景掛起測試。
- 測試音樂 XAMP.mp3 與同內容 XAMP-Next.mp3 已放入 App 的 Documents，可從「＋」→「檔案」→「我的 iPhone」→ XAMP 匯入，以驗證多首切歌。音樂未加入 repo。
- iPhone 鏡像起初顯示手機使用中，重連後顯示找不到 iPhone；尚未完成真機播放、背景與鎖定按鈕驗收。安裝與啟動成功不代表播放驗收通過。

## 霧白唱片改版（2026-10-31）

- 依使用者參考圖改為冰藍／蜜桃背景、白色播放表面、彩色條帶唱片與紅色控制。首頁依序顯示最近匯入、專輯收藏及喜歡的歌曲，無收藏時回退到所有歌曲摘要。
- 保留三分頁與 MiniPlayer；匯入移到首頁選單、專輯區標題旁與空音樂庫。新增所有歌曲完整列表，保留專輯詳情、搜尋及清單功能。
- 大唱片按 33⅓ RPM 視覺旋轉；非播放、背景或 Reduce Motion 時暫停。外圈固定放射線為裝飾，不是頻譜。系統 Now Playing 的預設封面同步使用唱片圖案。
- 波形由 AVAudioFile 背景分塊讀取，以檔案樣本計算；關閉畫面與切歌會取消工作。無法讀取時回退到 Slider。可點按／拖曳定位，提供 VoiceOver 五秒調整與選單十秒前後跳轉。
- 19 項測試通過，Simulator 與 iphoneos 簽署編譯成功。新版已安裝並啟動到 iPhone 17 Pro；真機鎖定控制驗收仍待完成。
- iPhone 17 已檢查深色首頁與淺色首頁／播放頁。iPhone SE／375pt 的播放按鈕曾被擠出畫面，已縮小唱片、收緊間距，直向與橫向均完整可見。真實 XAMP.mp3 點按波形後進度為 1:45，暫停於 1:52。
- 最大輔助字級文字可換行；完整大字級捲動與 VoiceOver、Reduce Motion、減少透明度及 iPad 尚未完成手動驗收。
- 以實色 token 計算：淺色 SecondaryText 對 MistBlue／MistPeach／Surface 分別 4.55／4.65／6.19:1；深色對兩個漸層端點分別 6.59／7.15:1。主按鈕淺色白字對紅底 5.08:1，深色字對粉紅底 6.35:1。Glass 疊加效果另以畫面檢查。
- 最終截圖：`record-library-light.png`、`record-player-light.png`。測試音樂只在本機／裝置中，沒有加入 repo。

## Monochrome 0.3.0（2026-10-31）

- 以使用者最新五張圖取代彩色唱片方向，落實 Inter Regular／Medium／SemiBold／Bold 與 #171C26／#6C7689／#A4AAB7／#FFFFFF 色碼。
- 完整 Now Playing 頁、方形專輯封面與陰影、置中歌名／演出者、黑白真實波形與黑色圓形播放鍵。Home／Search／Library／Hotlist 自訂四分頁取代系統 Glass 分頁；專輯頁使用深色 MiniPlayer 與白色圓弧頂角導覽。
- 專輯詳情依圖改為封面與資料雙欄、三個操作、Play／Shuffle 與編號歌曲列。演出者連結帶入搜尋，已確認找到一首實際歌曲。
- 真正讀取音樂內嵌封面，背景縮圖與共享快取；XAMP.mp3 讀到自身的藍紫色封面，保留圖片原色。沒有圖片時使用原創黑白紋理封面。系統 Now Playing 使用可用的實際封面。
- 21 項測試通過，新增 Inter 打包註冊與沒有封面時不中斷音訊的驗證。Simulator 與 iphoneos 簽署編譯成功，最新版已重新安裝並啟動至 iPhone 17 Pro。
- iPhone 17 已實測播放、暫停、暫停後波形定位至 1:04、Library／Search 切換與專輯演出者搜尋。音樂在驗收後保持暫停。
- iPhone SE／375pt 直向與橫向確認所有主要控制可見。修正原本導覽覆蓋播放鍵與深色背景延伸到手勢區的問題；內容與底部導覽使用獨立高度。
- 最大輔助字級已確認換行；完整捲動驗收遇到 CUA windowNotFoundAtPosition，未宣稱完成。VoiceOver、深色模式全部流程、iPad 與真機鎖定按鈕仍待人工驗收。
- 截圖：`monochrome-player-light.png`（真實音樂、暫停於 1:04）、`monochrome-album-light.png`。Inter 的 OFL 授權與字體一起打包，音樂不加入 repo。

## 真機文字整體放大修正 0.3.1（2026-10-31）

- 使用者提供 iPhone 17 Pro 的四頁截圖，分頁標籤、歌名與列表一起變大。上版所有 Inter 都使用 relativeTo 字體並沿用裝置 Dynamic Type；將模擬器從 Large 改成 xxxLarge 後重現相同放大模式。真機當時鎖定，未讀到其精確類別，沒有更動手機全系統設定。
- App 邊界新增預設「設計標準」，使用 iOS 標準 Large 字級，保持參考比例；設定另提供「跟隨系統」，保留需要大字級的使用方式。套用範圍包括播放頁、分頁、列表與設定表單。
- 新增 ImageRenderer 實際文字渲染尺寸測試：設計模式在 Large／xxxLarge／accessibility5 下大小一致，系統模式仍能放大；全部 22 項測試通過。
- 系統保留 xxxLarge 時，Simulator 的播放頁、Hotlist 列表與分頁列已確認使用標準字級。設定顯示「文字大小、設計標準」與版本 0.3.1。驗收後還原模擬器原本的 Large 設定。
- 真機版編譯、簽署與安裝成功；既有音樂庫保留。修正只涉及字級策略與設定，未改音訊核心。
