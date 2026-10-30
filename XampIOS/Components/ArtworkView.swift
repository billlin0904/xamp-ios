import SwiftUI

/// Original, code-drawn demonstration covers. No third-party album artwork is bundled.
struct ArtworkView: View {
    var style: ArtworkStyle
    var cornerRadius: CGFloat = 12

    private var palette: [Color] {
        switch style {
        case .forest: [Color(red: 0.08, green: 0.28, blue: 0.23), Color(red: 0.62, green: 0.76, blue: 0.53)]
        case .dusk: [Color(red: 0.35, green: 0.13, blue: 0.17), Color(red: 0.95, green: 0.64, blue: 0.40)]
        case .ocean: [Color(red: 0.05, green: 0.20, blue: 0.33), Color(red: 0.30, green: 0.66, blue: 0.74)]
        case .lilac: [Color(red: 0.18, green: 0.13, blue: 0.31), Color(red: 0.65, green: 0.54, blue: 0.75)]
        case .ember: [Color(red: 0.25, green: 0.08, blue: 0.12), Color(red: 0.77, green: 0.27, blue: 0.24)]
        case .sand: [Color(red: 0.32, green: 0.27, blue: 0.19), Color(red: 0.85, green: 0.77, blue: 0.57)]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    let orb = CGRect(x: w * 0.37, y: h * 0.20, width: w * 0.64, height: h * 0.64)
                    context.fill(Path(ellipseIn: orb), with: .color(.white.opacity(0.12)))
                    for index in 0..<14 {
                        let y = h * (0.44 + Double(index) * 0.038)
                        var path = Path()
                        path.move(to: CGPoint(x: -w * 0.12, y: y))
                        path.addCurve(to: CGPoint(x: w * 1.12, y: y - h * 0.23),
                                      control1: CGPoint(x: w * 0.20, y: y - h * 0.45),
                                      control2: CGPoint(x: w * 0.76, y: y + h * 0.22))
                        context.stroke(path, with: .color(.white.opacity(0.23)), lineWidth: max(0.6, w * 0.003))
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("XAMP / SESSIONS")
                        .font(.system(size: width * 0.055, weight: .medium, design: .monospaced))
                        .tracking(width * 0.008)
                    Spacer()
                    Text(String(format: "%02d", style.rawValue + 1))
                        .font(.system(size: width * 0.30, weight: .light, design: .rounded))
                    Text("A PLACE FOR YOUR MUSIC")
                        .font(.system(size: width * 0.038, weight: .medium, design: .monospaced))
                        .tracking(width * 0.003)
                }
                .foregroundStyle(.white)
                .padding(width * 0.09)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct DemoBadge: View {
    var body: some View {
        Label("UI 預覽", systemImage: "sparkle")
            .font(.caption.weight(.medium))
            .foregroundStyle(Color("SecondaryText"))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quaternary, in: Capsule())
            .accessibilityLabel("UI 示範模式，不會播放聲音")
    }
}

struct TrackRow: View {
    @Environment(LibraryModel.self) private var model
    var track: Track
    var collection: [Track]? = nil
    var showArtwork = true

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.select(track, from: collection)
            } label: {
                HStack(spacing: 12) {
                    if showArtwork {
                        ArtworkView(style: track.artwork, cornerRadius: 7)
                            .frame(width: 52, height: 52)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title)
                            .font(.body.weight(model.currentID == track.id ? .semibold : .regular))
                            .foregroundStyle(model.currentID == track.id ? Color.accentColor : .primary)
                            .lineLimit(2)
                        Text(track.artist)
                            .font(.subheadline)
                            .foregroundStyle(Color("SecondaryText"))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(track.timeLabel)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color("SecondaryText"))
                }
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(track.title)，\(track.artist)")
            .accessibilityHint("選取歌曲並預覽播放狀態")

            Menu {
                Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                       systemImage: model.favorites.contains(track.id) ? "heart.slash" : "heart") {
                    model.toggleFavorite(track)
                }
                Button("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward") { model.playNext(track) }
                if !model.playlists.isEmpty {
                    Menu("加入播放清單", systemImage: "text.badge.plus") {
                        ForEach(model.playlists) { playlist in
                            Button(playlist.title) { model.add(track, to: playlist.id) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(track.title) 的更多選項")
        }
    }
}
