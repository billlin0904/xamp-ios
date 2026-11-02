import SwiftUI

struct PrivacyPolicyView: View {
    private let sections: [(String, String)] = [
        ("資料保存在本機", "匯入的音樂、歌曲資訊、封面、波形、播放清單、喜歡的歌曲與外觀偏好保存在 App 內。音訊解碼、PCM → DSD 轉換與相關處理均在裝置上執行。"),
        ("卡拉 OK 與錄音", "你主動製作伴奏時，App 使用內建模型在此裝置分離人聲與伴奏，不上傳音訊，也不連線至 AI 服務。產生的伴奏與人聲保存在本機快取，可在卡拉 OK 面板移除；系統也可能清除快取。只有在你允許麥克風並按下開始錄音後才收音；暫停、切歌或離開 App 時會結束。歌聲與伴奏混合後保存在本機 Documents 的 Karaoke Recordings，可自行在「檔案」刪除，或由你使用分享功能匯出給所選對象。App 不會自動分享或上傳錄音。"),
        ("不追蹤、不收集", "XAMP 2 沒有開發者帳號服務、廣告、追蹤或分析 SDK，也不會自動將你的音樂、音樂庫或使用資料傳送到開發者伺服器或第三方 AI 服務。"),
        ("你主動搜尋的網路歌詞", "只有在你按下「搜尋歌詞」時，App 才會把填寫的歌名、演出者及歌曲長度傳送至所選的網易雲音樂、酷狗或 LRCLIB；自動模式會查詢多個來源。搜尋時會讀取少量候選歌詞，以優先顯示逐字同步版本，預覽則重用已讀取內容或向該來源要求指定版本的歌詞；服務也會收到網路連線必要資訊，例如 IP 位址。App 不會上傳音訊、封面、檔案路徑或整個曲庫，不登入這些平台，也不保存其 Cookie。你確認套用的歌詞與來源會保存在本機；未搜尋時不連線查詞。第三方服務依其各自政策處理請求。"),
        ("你選擇的檔案與系統服務", "檔案選擇器只存取你授權選取的檔案，匯入後會在 App 內保存副本。iCloud 或其他檔案供應商、系統備份、Apple 診斷功能，以及你主動開啟的外部支援網站，依各服務的設定與隱私政策處理資料。"),
        ("背景與鎖定畫面", "為提供背景播放與系統播放控制，XAMP 2 會把目前歌曲名稱、演出者、專輯、封面、進度與播放狀態提供給 iOS 的 Now Playing 系統介面。"),
        ("保留與刪除", "音樂庫保留在 App 內，直到你移除 App 或透過系統刪除其資料。移除 App 會一併刪除這些本機副本；請保留原始音樂檔案。系統備份的保留或刪除由你的系統設定控制。"),
        ("聯絡與問題回報", "可透過下方 GitHub 問題回報頁與開發者聯絡。請避免公開貼上私人音樂檔、個人資料或完整裝置紀錄。XAMP 2 不會替你自動附加這些資料。")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("最後更新：2026 年 11 月 2 日")
                    .font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                ForEach(sections, id: \.0) { title, text in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.inter(.headline, weight: .semibold))
                        Text(text).font(.inter(.body)).lineSpacing(5)
                    }
                }
                Link("GitHub 問題回報", destination: URL(string: "https://github.com/billlin0904/xamp2/issues")!)
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
            .padding(24)
        }
        .background(Color("Canvas"))
        .foregroundStyle(Color("PrimaryText"))
        .navigationTitle("隱私權政策")
        .navigationBarTitleDisplayMode(.inline)
    }
}
