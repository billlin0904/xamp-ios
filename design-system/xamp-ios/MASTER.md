# XAMP 2 iOS — Monochrome 0.4.2

## 依據

以使用者 2026-10-31 提供的五張 Inter／Monochrome 參考圖為準，取代上一版霧白彩色唱片方向。ui-ux-pro-max 的 Minimalism & Swiss Style 僅補充留白、對比與層級原則，SwiftUI 指引補充 Dynamic Type；圖片中的版型、比例與色碼優先。

## 字體與顏色

- 英數使用正式隨 App 打包的 Inter 4.1 Regular／Medium／SemiBold／Bold；中文由 iOS 字型後備提供。
- 淺色主文字與主控制 #171C26，次文字 #6C7689，裝飾灰 #A4AAB7，畫布 #FFFFFF。
- 選中歌曲與次要操作為極淺灰表面；黑色 MiniPlayer 保持白字、淺灰演出者與白底暫停鍵。
- 字體以 Font.custom(relativeTo:) 支援 Dynamic Type；預設「設計標準」在 App 邊界採 iOS 標準 Large 類別，保持參考版面比例。「設定 → 文字大小 → 跟隨系統」會恢復裝置的 Dynamic Type。只改 XAMP，不更動全系統文字大小。圖示採一致的 SF Symbols，主要觸控範圍至少 44pt。
- 不使用彩色唱片、放射線、漸層畫布或 Glass 分頁。音樂本身的封面保留原始顏色。
- XAMP 2 品牌標誌沿用桌面版原始粉紫色播放圖案，保留比例與留白。iOS AppIcon 使用 XampGlass.icon 原生分層資產與 1024px RGBA 透明前景，不烘焙底色或預先裁圓角；主畫面背景材質由 iOS 外觀控制，「透明」模式可透出桌布，預設模式仍有系統表面；App 桌面名稱、設定頁與 README 統一使用 XAMP 2。操作圖示與其他介面仍使用黑白灰主題。

## 四分頁與播放頁

固定白底四分頁 Home／Search／Library／Hotlist。Home 有目前歌曲時直接顯示 Now Playing；空音樂庫提供匯入。Search 搜尋真實音樂庫；Library 瀏覽專輯與全部歌曲；Hotlist 保留喜歡的歌曲與播放清單。

Now Playing 採完整頁面：頂部收合、置中標題、佇列；大張正方形圓角封面與柔和下投影；中間歌名／演出者，兩側為喜歡／更多；黑灰真實波形及其下左右時間；底部依序隨機、上一首、黑色圓形播放、下一首、單曲重複。四分頁始終可用。

從 MiniPlayer 開啟播放頁後，收合會回到原分頁；分頁切換會收合完整播放器。播放頁不重複顯示 MiniPlayer。

## 專輯與清單

專輯詳情：自訂返回／搜尋列、左方圓角封面、右方 Album／歌曲數／專輯名／演出者與三個操作；再往下為黑底 Play、淺灰 Shuffle，接著為無分隔線編號歌曲列。播放中的歌曲以小型播放標記及淺灰背景表示。

三個操作分別是加入播放清單、本機副本資訊、更多選項；不顯示沒有實作的下載行為。演出者連結會帶入搜尋內容。

播放頁以外顯示深色 MiniPlayer：封面、歌名／演出者、喜歡、白色圓角方形播放鍵。其下白色分頁列使用圓弧頂角。

## 封面與波形

優先讀取音樂檔 commonMetadata 的內嵌封面，在背景解碼並縮圖至最長邊 900px；共享 32MB 記憶體快取，沒有圖片時用原創黑白紋理封面。系統 Now Playing 同步可用的實際封面。

波形從實際音訊樣本分塊讀取；關閉畫面或切換歌曲可取消，失敗時回退至 Slider。播放進度前為深色、後為淺灰；可點按／拖曳定位，VoiceOver 五秒調整，更多選單另提供十秒跳轉。不是音質、頻譜或輸出取樣率指標。

## 自適應與功能邊界

底部導覽佔用獨立佈局高度，內容不能畫在播放鍵或導覽下面。小螢幕收緊間距，橫向採封面／控制雙欄；長文字與輔助字級允許捲動。沒有自訂自動旋轉或裝飾動畫。

保留本機匯入、XAMP C++ PCM 播放、清單與喜歡的歌曲持久化、audio 背景模式與遠端命令；沒有加入 DSD、桌面 DSP、升頻、刪歌或 bit-perfect 保證。真機鎖定畫面操作仍需獨立驗收。

字體來源：https://github.com/rsms/inter/releases/tag/v4.1
授權：XampIOS/Resources/Fonts/Inter-LICENSE.txt（SIL Open Font License 1.1）
