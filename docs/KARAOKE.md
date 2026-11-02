# 1.7.0 (27)：假名注音、雙行歌唱模式與錄音

## 日文漢字注音

歌唱模式預設在日文漢字上方顯示平假名，例如「夢／ゆめ」、「見る」的「見／み」。舞台右上歌詞選項 →「顯示假名」可關閉，偏好保留於裝置。保留原歌詞、逐字時間與雙行切換，普通歌詞閱讀頁不改動。

- 沿用桌面 Furigana 的 MeCab＋IPADIC 分詞／讀音欄位與送假名尾碼裁切方式。新增共享 `base/ios/furigana` C++ 適配，使用靜態 MeCab 和公開 Core Foundation 的片假名轉平假名功能，取代桌面動態函式庫載入。共享適配與 bridge 已同步至原本 xamp2 checkout。
- MeCab 0.996 與 IPADIC 2.7.0-20070801 來源固定至 upstream revision `61b90ba6e669dc2d7d533d4a80d206f3b31d52b1`，archive SHA 與來源清單隨 Vendor 保留。採 MeCab 的 BSD 授權選項，IPADIC 原授權全文保留於 App 與資源。來源：[MeCab](https://taku910.github.io/mecab/)、[固定原始碼](https://github.com/taku910/mecab/tree/61b90ba6e669dc2d7d533d4a80d206f3b31d52b1)。
- Swift actor 序列化讀音處理、保留最多 256 行快取，不在音訊回呼或動畫每幀查字典。日文判斷獨立於中文繁體轉換，中文長句、英文與韓文不加日文讀音。短漢字句會參考同一份歌詞的日文上下文。
- 原字串先完整分析，UTF-16 範圍對應 Core Text；拆句不切開同一組漢字注音。片尾單一假名優先與前句合併略縮字級。原始 LRC／YRC／KRC、詞時間、Unicode／空白／標點保持原樣。
- [Core Text Ruby Annotation](https://developer.apple.com/documentation/coretext/kctrubyannotationattributename) 負責假名與原文的排版，兩份已排版文字以真實字詞時間裁切白／紫高亮。更新播放位置只更新裁切，不重新查字典或排版整句。無讀音、字典不可用、超長輸入則保留原本顯示。
- 讀音屬字典推定；人名、當て字、歌曲特殊唱法可能與實際演唱不同。不會從人聲辨識或替假名捏造時間。

`python3 Scripts/build_core.py` 會先呼叫 `Scripts/build_furigana_resources.py`：由固定來源建置 Mac 字典工具，將 IPADIC EUC-JP 原始資料編成 UTF-8 字典，並驗證產物 SHA256。App 內字典約 51 MiB；生成的 `.dic`／`.bin` 不簽入 Git，原始碼、建置腳本與 manifest 保留。iPhone／arm64 Simulator 都從原始碼建置靜態執行庫，不封裝 Homebrew 的 macOS dylib。

模擬器 114 項測試／18 suites 通過。新增確認 MeCab 讀音與送假名、空白／emoji／擴充漢字原文重建、UTF-16 對齊與語言回退、漢字讀音整組拆句、原生 Ruby 空間與逐字掃色。像素測試的原文高度 70 pt、注音高度 91 pt，唱過像素隨時間為 0／591／3182，版面高度不隨掃色變動。375 pt 直／橫向與深色 iPad 已操作檢視，假名開關開／關皆正常。

最終句尾微調後，模擬器與使用者 iPhone 17 Pro 的 18 項卡拉 OK 整合測試皆通過；真機 Ruby 像素結果同為 0／591／3182。此處收音測試仍使用合成輸入，沒有錄製環境聲或代替使用者授予麥克風權限。Release 1.7.0 (27) 已通過嚴格簽章驗證、安裝並成功啟動；更新前後曲庫索引完全一致，184 首歌曲保留。新增共享 C++／bridge 檔案與原 xamp2 checkout 位元組一致，1270 個 vendored core 檔案 manifest 驗證通過。

![375 pt 直向假名歌詞（自撰測試歌詞）](screenshots/furigana-375-portrait-1727.png)

![375 pt 橫向假名歌詞（自撰測試歌詞）](screenshots/furigana-375-landscape-1727.png)

![iPad 假名歌詞（自撰測試歌詞）](screenshots/furigana-ipad-1727.png)

## 雙行歌唱畫面

歌詞頁麥克風 → 歌唱模式，使用深色舞台與雙行大字。兩個位置固定，上行唱完下行接續，已完成的行位置顯示接下來一句；文字不整頁捲動。正在唱／接著唱以文字與 VoiceOver 狀態區分，短橫向省略視覺狀態標籤，把空間留給歌詞，語音狀態仍保留。一般閱讀歌詞不變。

- YRC／KRC／增強 LRC 使用原有字詞開始／結束時間，白字逐字掃成品牌紫色；暫停凍結，跳轉重新定位，減少動態效果時沿用實際播放進度而不額外外插。
- 窄畫面優先在真實字詞時間邊界切成短句，保留 Unicode 原字與全部時間，不平均分配音節時間。較長的單一時間片段可縮放以適應行寬。
- 同時間的原文／譯文優先選逐字原文，避免譯文占用下一句位置；重疊句切分後仍依實際時間排序。
- 僅逐行時間的 LRC 顯示逐行切換，不假造掃色。TXT 沒有同步時間時回退為可捲動閱讀；缺歌詞可找網路或匯入本機。
- 有明確第一句開始時間時顯示前奏倒數；句尾有明確結束時間且下句至少相隔三秒時顯示間奏倒數。
- 原有練唱、原唱音量、錄音、回聽與返回流程保留；進入畫面不會自動開始播放或開啟麥克風。

此為 XAMP 自行設計的雙行卡拉 OK 顯示，不是 DAM／JOYSOUND 官方服務或資產；本次不含音高線、音準評分或背景影片。

1.7.0 (26) 模擬器 110 項測試／18 suites 通過。新增覆蓋上下行交替與反向跳轉、真實字詞拆句與譯文選擇、無時間歌詞回退、前奏／間奏與重疊時間。375 pt 直向及短橫向、深色 iPad 與部分逐字高亮已操作檢視；短橫向的狀態標籤改為精簡排列，避免第二行超出舞台及碰到播放控制。

Release 1.7.0 (26) 已通過建置、嚴格簽章檢查，並安裝及成功啟動於使用者的 iPhone 17 Pro。安裝前後曲庫索引完全一致，184 首歌曲保留。舞台白字／紫字在最亮背景透入的情況下對比約 16.95:1／10.8:1；本次未重新做實際麥克風或耳機試唱。

![iPad 橫向雙行歌唱模式（自有歌詞 fixture）](screenshots/karaoke-stage-ipad-landscape-1726.png)

![iPad 直向雙行歌唱模式（自有歌詞 fixture）](screenshots/karaoke-stage-ipad-portrait-1726.png)

## 使用

1. 一般歌詞頁保留閱讀；點右上方麥克風「進入歌唱模式」，或歌曲更多選單的同名入口，才顯示練唱／錄音操作。進入不自動製作伴奏、開始播放或要求麥克風權限。
2. 按「開始練唱」才準備伴奏並開始練唱；首次製作保持 App 在前景，可取消。已有快取時直接使用；不開啟麥克風。
3. 調整「原唱音量」：0% 為伴奏，100% 加回模型分出的人聲；同一條音訊時鐘同步播放，不因調整音量而重新定位。右上滑桿圖示開啟「歌唱設定」，可移除當前伴奏快取。
4. 點左上返回歌詞，恢復原先播放方式並保留當前位置及播放／暫停狀態；若正在錄音則先停止並儲存。普通歌詞頁不顯示練唱／錄音控制。逐字歌詞與點詞定位沿用原本功能。

伴奏支援目前可解碼的本機音樂，單曲最長 10 分鐘。分離效果取決於混音，和聲與樂器可能出現殘留或失真；100% 原唱重建與原始 44.1 kHz PCM 相符，但可能有共同的防削波衰減。尚未加入音準評分或自動替歌曲產生逐字時間。

## 唱歌與錄音

伴奏準備好後，歌唱模式的「開始錄音」才要求系統麥克風權限，再從目前歌曲位置播放並收音。歌曲已到結尾時從頭開始。使用者必須親自允許麥克風；拒絕時顯示開啟系統設定入口。錄音中顯示計時與「停止並儲存」。右上波形圖示開啟獨立「我的錄音」清單，可試聽／分享；儲存後也有「回聽」入口。

1.7.0 (25) 的 106 項模擬器測試（18 suites）通過，新增整合測試確認練唱不改變麥克風權限、返回時的播放位置／狀態，以及取消後不啟動播放。375 pt 小螢幕直向與橫向已操作一般歌詞 → 歌唱 → 返回、伴奏準備、設定與錄音清單；未代替使用者開啟麥克風。

Release 1.7.0 (25) 建置與嚴格簽章驗證通過，已安裝並成功啟動於使用者的 iPhone 17 Pro。更新前後 library.json 完全一致，184 首曲目保留。深色 iPad 已確認入口、按鈕對比及返回行為；本版未另做實體麥克風／耳機錄音測試。

![歌唱模式（自有音樂與歌詞介面 fixture）](screenshots/singing-mode-375-1725.png)

![深色 iPad 歌唱模式](screenshots/singing-mode-ipad-dark-1725.png)

- 「停止並儲存錄音」結束後製作 M4A，顯示在「我的錄音」，可試聽或叫出系統分享。檔案存於 Documents/Karaoke Recordings，可從「檔案 → 我的 iPhone／iPad → XAMP 2」存取；檔名含歌名與唯一短 ID，JSON 保存歌名、演出者、日期、時長。
- 戴耳機可選開啟「耳機耳返」，聽到自己的聲音；預設關閉，手機喇叭與聽筒不允許耳返。外接 USB／藍牙路由不依品牌型號篩選。為避免喇叭聲被麥克風重錄，建議戴耳機；藍牙及外接硬體的延遲須實際試唱確認。
- 暫停、seek、切歌、歌曲結束、音訊中斷、輸入／輸出路由改變，或 App 進背景／鎖定時，結束並儲存當次錄音；一般音樂的背景播放行為保留。麥克風圖必須隨輸入引擎停止而關閉。沒有按開始錄音不收音。
- 收音使用 playAndRecord；原始 PCM／DSD 播放偏好保留。結束時停止輸入引擎、回到 playback，還原先前的 I/O buffer 偏好。耳返增益不影響原唱滑桿；錄音期間原唱混合比例固定。
- 麥克風透過獨立 mixer 轉為 44.1 kHz 雙聲道，tap 位於耳返靜音之前，因此關閉耳返仍能錄音。tap 回呼由非 MainActor 工廠建立，鎖保護寫檔及統計，不跨執行緒修改 UI。
- 用第一個 tap 的 host time 與伴奏排程 host time 對齊，前置收音裁切、較晚的收音補空白；並依實際錄到的結尾裁切，避免未送達的 tap 尾端緩衝被誤當歌聲。tap 結束有最多一個緩衝的尾段粒度，並非 sample-exact 的錄音停止。不同硬體的輸入／輸出延遲尚未逐一校準。
- 停止後以固定大小 PCM chunks 混合歌聲、伴奏及選定的原唱音量，第一遍量測 peak，第二遍共同衰減後編碼 256 kbps AAC／M4A。來源檔與伴奏不改寫；儲存失敗保留工作檔並可重試。完成音訊及 metadata 後才移除工作檔。

本次 105 項模擬器測試及 9 項 iPhone 17 Pro 卡拉 OK 測試通過，包含合成輸入經真實 engine／tap（耳返關閉且零可測洩漏）、正負時間差、混音數值、M4A 編碼／重試及錄音清單持久化。真機測試使用合成輸入，沒有代替使用者授予麥克風權限或錄製環境聲音；實際麥克風、耳機延遲與主觀音質待使用者允許後試唱。375 pt iPhone UI 已操作捲動、試聽與系統分享；清單示例為自有 XAMP 音樂介面 fixture。

Release 1.7.0 (24) 已安裝到使用者的 iPhone 17 Pro，更新前後 library.json 完全一致，184 首歌曲保留。使用者解鎖後，已由 devicectl 成功啟動新版；實際麥克風收音仍由使用者按開始並授予權限後試唱。

![iPad 的唱歌入口](screenshots/singing-entry-ipad-1724.png)

![375 pt iPhone 錄音清單（自有音樂介面 fixture）](screenshots/singing-recordings-375-1724.png)

## 播放與處理

- HTDemucs Core ML 模型隨 App 打包，無音訊上傳／模型服務／登入；MIT 授權隨 App 保留。首次製作成本由裝置能力與曲長決定，尚未宣稱長時間熱穩定效能。
- 前處理以現有 C++ 解碼器轉為 44.1 kHz 雙聲道，這是模型需求。每段 343980 frames（7.8 秒），25% 重疊、三角窗 overlap-add，Accelerate 處理 STFT／iSTFT。記憶體不隨完整曲長線性增加。
- 模型估計人聲，伴奏以原訊號減人聲形成。AVAudioEngine 的兩個 AVAudioPlayerNode 以同一 host time 起播、同一 frame 定位，原唱滑桿只控制人聲音量。全曲共用 peak gain，避免混音削波。
- 卡拉 OK 使用 PCM；不會將混音資料當成 DoP。使用者的 DSD／重採樣偏好保留，關閉後回復；一般音樂播放繼續使用現有 C++ 核心。
- 暫停、seek、歌曲結尾／佇列與系統 remote command 沿用 LibraryModel。產生伴奏期間切歌、進背景或記憶體警告會取消工作；同步 Core ML prediction 結束後檢查取消。
- 快取位於 Caches/XAMP/Karaoke，以原檔串流 SHA256 加模型／執行策略版本為 key；兩個 CAF 與 ready.json 完成後才原子移入。上限 768 MiB，依最近使用時間清理，OS 亦可移除。原始音樂與曲庫索引不改寫。

## 逐字掃色

使用公開 SwiftUI TextRenderer，自訂 TextAttribute 保留字詞起訖，在原生文字 shaping／換行結果上裁切高亮。YRC、KRC 與增強 LRC 的時間保留到繁體轉換後；舊快取未提供結束時間時，使用下一個實際時間邊界，沒有逐字資料則顯示逐行同步。播放時 30 fps；暫停固定在實際進度。此處為自行實作，沒有調用 Apple Music Sing 的私有功能。

參考：[Apple TextRenderer](https://developer.apple.com/documentation/swiftui/textrenderer)、[WWDC24 Create custom visual effects with SwiftUI](https://developer.apple.com/videos/play/wwdc2024/10144/)。

## 模型建置

二進位模型約 200 MB，不加入 Git。來源為 [HTDemucs](https://github.com/facebookresearch/demucs) 與 [demucs-coreml-ios](https://github.com/tsyrenov1987/demucs-coreml-ios/tree/8bc00d620eada4c75dc668c37704feb675be2f59)，轉換腳本及授權保存在 Scripts/KaraokeModel。SOURCE.json 記錄來源 revision、權重與產物 SHA256。

在有 Xcode 的 Apple Silicon Mac，使用 Python 3.12 的獨立虛擬環境：

```sh
python3.12 -m venv .venv-karaoke
.venv-karaoke/bin/python -m pip install -r Scripts/KaraokeModel/requirements.txt
.venv-karaoke/bin/python Scripts/build_karaoke_model.py --convert
python3 Scripts/generate_project.py
```

第一次轉換從 Meta 官方來源下載預訓練權重，不使用使用者音樂；轉換後以 PyTorch 與 Core ML 數值比較，相關性須大於 0.98，否則停止。已有 mlpackage 時，`python3 Scripts/build_karaoke_model.py` 驗證 manifest 並以 coremlcompiler 生成 mlmodelc，Xcode 複製 mlmodelc 至 App。

本次 macOS 完整精度轉換驗證 correlation 1.00000，MAE 印至小數六位為 0.000000。轉換環境 torch 2.11.0／coremltools 9.0 會提示 PyTorch 版本未在其官方測試矩陣內；模型必須通過數值檢查與 App 端 golden 回歸，不能只以轉換成功判定可用。App 固定 CPU Core ML，仍使用 Apple 最佳化向量運算與 Accelerate。半精度 CPU／GPU 模型在 iOS 真機未通過基準，改用完整精度 FP32 後通過；快取版本 fp32-v3 隔離舊策略產物。可用 `Scripts/KaraokeModel/generate_golden.py` 由未修改的 PyTorch HTDemucs 重建純合成音訊基準。

## 驗證（2026-11-02）

- iPhone 17 Pro Simulator：102 項測試、18 個 suite 通過。新增 6 項卡拉 OK 整合測試涵蓋時間／舊快取／OpenCC、原生渲染像素、Core ML 對獨立 PyTorch golden、實際重疊分離與取消／快取／來源保留、Apple 混音及 remote controls／切換位置保留。
- iPhone 17 Pro／iOS 27.0.1：6 項卡拉 OK 整合測試通過。Swift Accelerate + Core ML 對原 PyTorch 的 golden MAE 為左 0.000000358、右 0.000000399；一段 7.8 秒的合成訊號推論與還原約 4.34 秒。這是單段測試，不是完整歌曲的效能承諾。模擬器 golden MAE 左 0.000000497、右 0.000000547。
- 真機 FFT／逆 FFT 最大差異小於 0.0000001；伴奏與人聲重建誤差小於 0.000001。Apple 混音圖在原唱 0／50／100% 的最大誤差小於 0.00000003。這些是數值驗證，不是人聲主觀音質評分。
- iPad Pro 13 M5 Simulator：透過系統檔案匯入自有 10 秒 XAMP 音樂、製作伴奏完成、音量百分比 0／50／100 更新；實際伴奏播放、暫停、點詞定位及部分詞語掃色已操作確認。
- Release 1.7.0 (23) 裝置建置成功，通過 `codesign --verify --deep --strict`。
- 已安裝並啟動於使用者的 iPhone 17 Pro。更新前後 library.json 完全一致，184 首曲目保留；未提交 App Store。

![原唱音量面板](screenshots/karaoke-controls-1723.png)

![暫停時的部分逐字掃色](screenshots/karaoke-word-sweep-1723.png)
