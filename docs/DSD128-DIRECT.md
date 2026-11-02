# 原取樣率 PCM → DSD128／DoP — 1.7.0 (21)

## 路徑

新模式保留來源 PCM 取樣率，直接送入現有 PCM→DSD 調變器，不先經 Apple SRC、SoXR、r8brain 或 libsamplerate。調變器內部的插值 FIR、噪音整形、headroom 與 dither 仍沿用共用 C 核心；「不做 PCM 重採樣」指沒有獨立的 PCM 取樣率轉換前級，並非省略 PCM→DSD 所需的內部插值。

| PCM 來源 | DSD 輸出 | DoP carrier |
| --- | --- | --- |
| 44.1／88.2／176.4／352.8 kHz | 5.6448 MHz | 352.8 kHz／24-bit |
| 48／96／192／384 kHz | 6.144 MHz | 384 kHz／24-bit |

96 kHz 的路徑是 **PCM 96 kHz → 調變器內部 ×64 → 6.144 MHz DSD → 384 kHz DoP**。6.144 MHz 屬於 48 kHz 時脈族的 DSD128；標準 44.1 kHz 時脈族的 DSD128 為 5.6448 MHz。若堅持輸出 5.6448 MHz，就不能同時保留這條整數倍率的 96 kHz 直接路徑。

僅接受表列的原始取樣率；32 kHz、非整數及其他來源會明確拒絕，不偷偷退回 44.1 kHz。舊 DSD64 模式與 PCM 重採樣偏好保留。

## 使用與裝置條件

設定 → 音訊輸出 →「PCM → DSD128（原取樣率，DoP）」。此模式會隱藏不適用的重採樣引擎／品質選單，並顯示原取樣率前級。變更設定會停止播放，下次按播放重新載入。

沿用一般 DoP 確認，另設 DSD128 確認，避免曾確認 DSD64 的裝置自動被視為支援新模式。沒有品牌／型號白名單。每次載入及開始播放都檢查單一有線雙聲道輸出、實際 carrier rate 與 100% 系統音量；RemoteIO 另驗證 24-bit signed integer aligned-high client 格式與硬體 rate／精度。協商失敗不播放、不重採樣 DoP、不回退另一個倍率。裝置、音量變更或 buffer underrun 會停止。

DAC 能接受 384 kHz PCM 不代表必然能解碼 6.144 MHz DSD DoP。App 不能從 iOS 公開能力資料可靠推知這項支援；實際 DSD 指示與音訊仍須用該 DAC 驗收。聆聽音量由 DAC 控制。

## 共用程式碼

先修改 xamp2 的 iOS C++ adapters／Objective-C++ bridge，再用 `Scripts/update_core_sources.py` 同步到 Vendor/XampCore。共用來源 481 個檔案已逐一比對 SHA-256；整份 vendor manifest 1162 個檔案驗證通過。

`pcm_dsd_converter.c` 本輪沒有修改，與 xamp2 Git HEAD 相同；SHA-256 為 `5c7dcace15381cd9989fd205740ab31d6145afb9075424111151141537cec434`。既有 C 核心已支援兩種時脈族，這次擴充串流格式計畫、native-rate 解碼入口、動態 DoP rate 與 iOS 設定。iOS 使用 AudioToolbox／RemoteIO 轉接，並不表示整套桌面播放器及裝置後端完全相同。

## 驗證 — 2026-11-01

- 95 項測試／17 suites 通過，包含舊 PCM、DSD64、重採樣、歌詞及音樂庫回歸。
- 2 秒 24-bit／96 kHz 合成 FLAC：解碼率維持 96 kHz，DSD 6.144 MHz，DoP 384 kHz，正確產生 768000 stereo carrier frames；8192／511 caller chunk 的逐位元輸出完全相同，05／FA marker 與 padding 正確。
- 支援的時脈族規劃、44.1 kHz 實際輸出長度、seek 歸零及近曲尾、重複 seek、失敗清空狀態、錯誤 carrier 與內建輸出拒絕均有測試。
- 96 kHz／30 kHz 合成正弦經轉換後可測得約 0.123 振幅，確認沒有先經過 44.1 kHz PCM 的低通前級。這不是完整音質或頻響認證。
- Apple Silicon Simulator 離線轉換約 0.764 秒／2 秒來源，非 iPhone 耗電、熱穩定性或長時間播放保證。
- Release 開發簽章與嚴格 codesign 驗證成功；已覆蓋安裝並啟動於 iPhone 17 Pro，實機回報 1.7.0 (21)。音樂庫仍為 184 首，其中 154 首使用既有 Documents 路徑，未移除 App 或重複複製音樂。
- 未自動啟用／播放實機 DSD128；6.144 MHz DAC 解碼與聽感尚待確認。Mac 鎖定使本輪模擬器 GUI 操作無法繼續；上述介面變更已通過編譯，尚未完成本輪 GUI 人工驗收。
