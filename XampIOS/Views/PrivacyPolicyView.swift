import SwiftUI

struct PrivacyPolicyView: View {
    private let sections: [(String, String)] = [
        ("資料保存在本機", "匯入的音樂、歌曲資訊、封面、波形、播放清單、喜歡的歌曲與外觀偏好保存在 App 內。音訊解碼、PCM → DSD 轉換與相關處理均在裝置上執行。"),
        ("不追蹤、不收集", "XAMP 2 沒有開發者帳號服務、廣告、追蹤或分析 SDK，也不會自動將你的音樂、音樂庫或使用資料傳送到開發者伺服器或第三方 AI 服務。"),
        ("你選擇的檔案與系統服務", "檔案選擇器只存取你授權選取的檔案，匯入後會在 App 內保存副本。iCloud 或其他檔案供應商、系統備份、Apple 診斷功能，以及你主動開啟的外部支援網站，依各服務的設定與隱私政策處理資料。"),
        ("背景與鎖定畫面", "為提供背景播放與系統播放控制，XAMP 2 會把目前歌曲名稱、演出者、專輯、封面、進度與播放狀態提供給 iOS 的 Now Playing 系統介面。"),
        ("保留與刪除", "音樂庫保留在 App 內，直到你移除 App 或透過系統刪除其資料。移除 App 會一併刪除這些本機副本；請保留原始音樂檔案。系統備份的保留或刪除由你的系統設定控制。"),
        ("聯絡與問題回報", "可透過下方 GitHub 問題回報頁與開發者聯絡。請避免公開貼上私人音樂檔、個人資料或完整裝置紀錄。XAMP 2 不會替你自動附加這些資料。")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("最後更新：2026 年 10 月 31 日")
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
