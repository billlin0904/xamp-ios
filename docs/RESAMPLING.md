# XAMP 2 — iOS 重採樣

1.7.0 (21) 新增原取樣率 DSD128：直接模式不套用本頁的 PCM 重採樣引擎／品質設定，亦不改寫既有 PCM 偏好。96 kHz → 6.144 MHz DSD → 384 kHz DoP。詳見 [原取樣率 DSD128](DSD128-DIRECT.md)。下列 DSD64 與重採樣驗收記錄保留供追溯。

## 使用

設定 → 重採樣：Apple 系統／SoXR／r8brain／libsamplerate。開源引擎提供省電、均衡、最高品質；SoXR 另提供線性／最小相位。PCM 目標可選自動跟隨音源、44.1、48、88.2、96、176.4、192、352.8、384 kHz。AVAudioSession 的 preferredSampleRate 是請求，最終以實際 session.sampleRate 建立解碼與 RemoteIO；若裝置採用另一取樣率，介面顯示要求與實際值。

DSD64 前級固定 44.1 kHz，沿用相同的引擎與品質，轉為 2.8224 MHz DSD64 後以 176.4 kHz／24-bit DoP 傳輸。原 PCM 目標偏好保留，切回 PCM 可繼續使用。同率時直接解碼，不強迫套用濾波。從未對封裝完成的 DoP 整數重採樣。保留既有 USB／雙聲道／176.4 kHz／100% 音量檢查與拔除停止行為。

變更輸出或重採樣設定會停止播放，下次按播放重新載入。0.7.0 的範圍為重採樣；1.7.0 (21) 已另外新增 DSD128 直接模式，目前仍未加入 EQ 或音量 DSP。

## 核心

- 共用桌面來源的 iOS PcmFileStream、Dsd64Stream、PcmPlayer 與 Objective-C++ bridge，再透過 update_core_sources.py 更新 iOS snapshot。
- Apple 路徑維持 ExtAudioFile 系統轉換。其他引擎讓 ExtAudioFile 先輸出音源原始取樣率的 stereo float，再由真正的選定引擎轉換；沒有先用 Apple 轉一次再假裝切換引擎。
- SoXR：MQ／HQ／VHQ、單一 worker、float32 interleaved IO；相位分別 50／0。
- r8brain：左右聲道分開 CDSPResampler、double 處理、2% transition band、96／144／180 dB attenuation，線性相位。
- libsamplerate：SRC_SINC_FASTEST／MEDIUM_QUALITY／BEST_QUALITY。
- 每次解碼 bounded 2048 input frames，保留濾波狀態、處理 EOF 尾端，總長依音源時長限制；seek 重建重採樣狀態，DSD seek 繼續既有暖機流程。工作在解碼 worker，RemoteIO callback 維持 FIFO 消費。
- 原有 bridge 方法保留 Apple 預設，波形分析與匯入驗證不受播放偏好影響。原生 bridge 拒絕未知引擎、非法品質。

## 來源與重建

完整來源／授權在 Vendor/XampCore/thirdparty；revision 與上游 archive 記錄於 RESAMPLER-SOURCES.json，各檔 SHA-256 由 SOURCE-MANIFEST.json 驗證。所有庫從原始碼編譯成 iPhone／Simulator arm64 static libraries 並合併 XCFramework，沒有連結 Mac Homebrew dylib。

執行 `python3 Scripts/build_core.py`、`python3 Scripts/generate_project.py` 再開 Xcode。SoXR 為 LGPL 2.1-or-later，r8brain 為 MIT，libsamplerate 為 BSD-2-Clause；App 的開源授權包含完整授權及 Ooura FFT notice。公開發行時須保留來源、授權與可重新連結修改版 SoXR 的建置材料；本 repo 的完整 App／庫來源與建置腳本供此用途，不能只發布無對應材料的 binary。

## 驗證

- 66 項測試、12 suites 全數通過（另含既有匯入、背景控制、歌詞與封面測試）。音訊測試集中在 serialized suite，避免 process-wide AVAudioSession 或同步 DSP fixture 互相干擾。
- 三引擎各驗證 96 → 44.1／48／192 kHz，時長／立體聲／不同 caller chunk 完全相同；seek 歸零、近曲尾、同率 bypass。
- 三引擎所有品質：96 → 48 kHz，保留左聲道 1 kHz、濾除右聲道 30 kHz，能量比低於 1e-5。
- SoXR 最小相位與線性相位輸出不同，但長度相同且數值有限。
- 三引擎接 DSD64：2 秒音源各輸出 352800 carrier frames，不同 chunk 完全相同、左右 marker 正確。Simulator 離線轉換約 0.35–0.41 秒／2 秒音源，此數字不是 iPhone 電池或長時間播放保證。
- 偏好非法值回復預設、DSD 前級連動且保留 PCM 選項、歌詞滑動方向與垂直／系統左緣排除皆有測試。
- Release device build 成功；0.7.0 (14) 已更新安裝、啟動於 iPhone 17 Pro，無移除 App 或更動實機 DoP 偏好。
- 2026-11-01 解鎖後，iPhone 17 Pro 模擬器完成實際右滑進歌詞／左滑回封面，SoXR 品質／相位／PCM 取樣率選單、DSD64 自動 44.1 kHz 前級、切回 PCM 保留 192 kHz 的操作驗證。截圖在 docs/screenshots/resampling-dsd64-070.png。測試完成恢復模擬器 Apple／自動／PCM 偏好。
- CoreDevice 再次確認實機為 0.7.0 (14)。本輪沒有重新開始真機 DAC 音訊測試；先前 DSD64 曾由使用者確認 DAC 顯示 DSD 且聲音正常，不能視為本次三種重採樣設定的實機音訊驗收。
