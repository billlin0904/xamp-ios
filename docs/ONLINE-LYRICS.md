# XAMP 2 0.6.1 (10) — 網路歌詞與較大字級

## 1.7.0 (18) OpenCC 台灣繁體

固定 OpenCC 1.4.2（`025f371dc76b598d77384fbdab90c937471844d8`），從原始碼編譯 iOS arm64 及 Simulator arm64 靜態 runtime，與 marisa 合併至 XampCore.xcframework；沒有載入 macOS 的 Homebrew 動態庫。Mac host 工具從同一份原始碼生成 s2tw 所需六個字典，隨 App 離線封裝。`Scripts/build_core.py` 會先驗證來源，再執行 `Scripts/build_opencc_resources.py`。相關 Apache／BSD 等授權隨 App 提供。

本機 LRC／內嵌歌詞、已有快取、網路歌詞預覽及播放頁都使用顯示副本轉換；套用網路歌詞時仍保存來源原文。actor 序列化原生 converter，避免阻塞 MainActor 及並行共用 converter。含假名或韓文、或被語言辨識判定為日／韓文的行保留原文；中日雙語行個別處理。純漢字短句語言辨識可能有歧義，這不是日中翻譯功能。

整句先轉換，避免「皇／后」分成逐字片段時失去詞語上下文。s2tw 字典的正常一對一字元轉換按原片段長度重新對應，保留每個時間戳、行 ID、來源及完整文字；不完整的逐字片段或字元數改變時保留整句與行時間，回到逐行顯示，不假造時間。原始 JSON／LRC 不會被繁體化覆寫。若字典載入失敗，保留原始歌詞並記錄錯誤。

80 項測試／15 suites 通過，包括 OpenCC 實際載入封裝字典、整句繁體、跨逐字邊界的多義字、emoji、日文／英文及來源保留、冪等性與異常片段處理，另驗證 Documents 路徑與舊曲庫相容。結果：`/tmp/xamp-opencc-documents-tests-final.log`。Release 簽署與嚴格 codesign 驗證通過，已覆蓋安裝到 iPhone 17 Pro。App Store 送審版本未變更。

上游：https://github.com/BYVoid/OpenCC/tree/ver.1.4.2

2026-11-01 09:06（台北時間）：iPhone 17 Pro 已安裝並成功啟動 1.7.0 (18)，沿用效期至 11 月 8 日的 Apple 官方離線開發描述檔。本輪另將使用者指定的 Documents 音樂資料夾完整傳入：250 檔、154 FLAC、11,216,656,066 bytes，逐檔比對大小及手機端完整 SHA-1，包含空目錄也已確認。曲庫直接引用 App Documents 相對路徑，沒有再次複製大型音訊；索引 184 首路徑全數存在，指定的舊獨立資料夾及 8 份私有音訊副本已移除，收藏／播放清單 ID 已重對應，2 份歌詞快取保留。原始音樂、索引及刪除檔案的復原對應保存在使用者 Mac，未加入 repo。沒有在本輪自動播放商業音樂或重測 DAC。

## 使用與資料

播放頁 → 文字泡泡切換歌詞 →「網路歌詞」。選來源、確認歌名與演出者，按搜尋，再從版本清單開啟預覽。只有按「使用這份歌詞」才會替換現有歌詞；搜尋、下載失敗或返回都保留原資料。目標固定為開啟搜尋時的歌曲，不會因背景切歌而寫到另一首。

只在主動搜尋時傳送填寫的歌名、演出者與長度；取得歌詞另傳版本 ID。不傳送音訊、封面、路徑或曲庫。使用不保存 Cookie 的 ephemeral URLSession；App 內隱私政策已補充。套用後以既有 app-owned JSON 原子儲存歌詞與來源，可離線重讀且相容舊快取。歌詞區顯示來源與版本資訊。

## 桌面對照與來源

依據桌面 `src/widget_shared/widget/worker/lyrics_source.cpp`：網易／163 移植 search/get 與 song/lyric、原文／翻譯配對，改用 HTTPS。酷狗／Kugou 移植 KRC 容器（krc1／XOR／有限大小 zlib 解壓）、相對逐字時間及翻譯。桌面 mobilecdn HTTPS 憑證不符，iOS 改向 HTTPS 歌詞主機直接查 keyword／duration，不增加 ATS 例外或略過憑證驗證。QQ Music 在桌面只有 EmptyLyricsSource，因此沒有加入不可用的 QQ 選項。

額外加入 LRCLIB：使用公開搜尋／讀取 API，附 client User-Agent，429／503 記錄各主機的 Retry-After（含 jitter），期限內手動重試也不發送請求。[官方 API 文件](https://lrclib.net/docs)。

來源可能因格式、區域與服務限制變動而無法使用；顯示可恢復錯誤，可改來源或匯入 LRC。每次最多 20 個版本，2 MB 回應上限、12 秒 request／20 秒 resource timeout。取消或變更查詢取消舊工作。只有實際逐字時間才顯示逐字效果。搜尋頁掛在播放器穩定層，旋轉不關閉搜尋。

## 字級

依使用者「像 Apple Music 再大一點」要求：歌詞 24 → 32 pt（Inter SemiBold／目前行 Bold）、播放歌名 24 → 28 pt、演出者 17 → 20 pt；歌詞模式上方歌名 17 → 20 pt、演出者 13 → 17 pt。版本歌名與預覽歌詞使用 20 pt。保留 App 跟隨系統文字大小模式，長行換行、歌詞可捲動、控制區獨立。

## 驗證（2026-10-31）

- 54 項測試、8 個 suite 通過，包含 URI 編碼、64-bit ID、候選去重與時長排序、翻譯／offset、錯誤與純音樂處理、KRC 容器與逐字／翻譯、大小界限、Retry-After、來源欄位／舊快取相容與失敗保留資料，沿用本機播放及 DSD 等測試。
- iPhone 17 模擬器：網易實際 HTTPS 查詢回傳 20 個版本，預覽可讀原文／翻譯，套用後來源與歌詞即時更新。測試沒有將這些歌曲或歌詞加入 App／Git。
- LRCLIB 實際搜尋回傳 20 個版本；預覽遇到來源限流／忙碌，正確顯示重試訊息並保留原歌詞。本輪沒有宣稱 live fetch 成功。
- 酷狗測試得到有效 JSON，但候選為空。KRC 解碼使用原創文字製作壓縮 fixture 驗證，本輪尚無真實酷狗歌詞下載成功紀錄。
- 32 pt 直向歌詞與 375 pt 小尺寸橫向實際檢查：長行可換行，播放控制可見。旋轉搜尋頁後查詢與結果保留。
- Release 真機編譯成功；2026-10-31 20:46（台北）已透過 CoreDevice 將 0.6.1 (10) 更新安裝到 iPhone 17 Pro，沒有移除 App 或清除曲庫。未替換已送審的 App Store 0.5.1 (8)。

畫面：[較大歌詞](screenshots/lyrics-large-061.png)、[網路搜尋](screenshots/online-lyrics-search-061.png)。大字歌詞畫面使用自製同步測試文字。

## 1.7.0 (17) 逐字優先與高亮

預設「自動（逐字優先）」同時查詢網易與酷狗，無候選時查詢 LRCLIB；仍可指定來源。每個來源最多預讀兩個最接近歌曲長度的候選，真正解析成功後才標示逐字／逐行／純文字。相近時長版本中逐字優先，差距明顯的版本不會只因逐字而搶到最前。未預讀結果維持未確認狀態。

網易先請求 /api/song/lyric/v1（yv／ytv／yrv=0），優先解析 YRC 與對應翻譯，沒有可用 YRC 則使用 LRC。新版端點不可用時可回舊逐行端點；限流不透過回退重試。YRC 使用絕對毫秒字時間，KRC 使用行內相對時間，兩者分開解析，不以平均切分偽造逐字時間。

搜尋與預覽共用五分鐘、最多八份的記憶體快取，取消查詢不再發送回退請求，套用仍需使用者確認。隱私頁同步說明多來源與少量候選預讀。

目前唱到的字使用 LyricHighlight：淺色紫色、深色亮紫色，未到時間的字使用次文字色；保留目前行字重與 selected 輔助狀態。兩種主題對比測試至少 4.5:1。實際畫面：[原創逐字高亮](screenshots/word-lyrics-highlight-170.png)。

74 項測試通過，涵蓋 YRC 絕對時間、翻譯、無效資料回退、逐字確認與排序、預讀上限、預覽快取、限流、取消與顏色對比。模擬器用自有 XAMP 音樂及原創歌詞驗證播放與高亮後已暫停。本輪實際線上查詢未成功：Mac 直接連線逾時、Simulator 顯示來源暫不可用；沒有宣稱新版 YRC 或酷狗已實網下載成功。

端點實作參考：https://github.com/neteasecloudmusicapienhanced/api-enhanced/blob/main/module/lyric_new.js
