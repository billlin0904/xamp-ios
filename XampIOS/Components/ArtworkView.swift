import SwiftUI

/// Monochrome original fallback; embedded album images take precedence in TrackArtwork.
struct ArtworkView: View {
    var style: ArtworkStyle
    var cornerRadius: CGFloat = 24
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let center = CGPoint(x: w * 0.5, y: size.height * 0.5)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.04, green: 0.065, blue: 0.095)))
            // Quiet foliage-like strokes behind the wood-grain label.
            for index in 0..<36 {
                let x = CGFloat(index % 9) * w * 0.13
                let y = CGFloat(index / 9) * w * 0.29
                var branch = Path()
                branch.move(to: CGPoint(x: x - w * 0.12, y: y + w * 0.22))
                branch.addQuadCurve(to: CGPoint(x: x + w * 0.15, y: y - w * 0.02), control: CGPoint(x: x + w * 0.06, y: y + w * 0.12))
                context.stroke(branch, with: .color(.white.opacity(0.035)), lineWidth: w * 0.018)
            }
            let radius = w * 0.335
            var crossSection = Path()
            for index in 0...160 {
                let angle = Double(index) / 160 * .pi * 2
                let rough = 1 + 0.022 * sin(angle * 11) + 0.014 * cos(angle * 29)
                let point = CGPoint(x: center.x + cos(angle) * radius * rough,
                                    y: center.y + sin(angle) * radius * rough)
                if index == 0 { crossSection.move(to: point) } else { crossSection.addLine(to: point) }
            }
            crossSection.closeSubpath()
            context.fill(crossSection, with: .color(Color(white: 0.84)))
            context.drawLayer { grain in
                grain.clip(to: crossSection)
                for ring in 1...58 {
                    let r = radius * CGFloat(ring) / 58
                    var line = Path()
                    for index in 0...100 {
                        let angle = Double(index) / 100 * .pi * 2
                        let ripple = 1 + 0.022 * sin(angle * 7 + Double(ring) * 0.04) + 0.01 * cos(angle * 19)
                        let point = CGPoint(x: center.x + cos(angle) * r * ripple, y: center.y + sin(angle) * r * ripple)
                        if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
                    }
                    grain.stroke(line, with: .color(.black.opacity(ring % 3 == 0 ? 0.19 : 0.075)), lineWidth: max(0.35, w * 0.0014))
                }
                for index in 0..<6 {
                    let angle = Double(index) * 1.08 + 0.24 + Double(style.rawValue) * 0.035
                    var crack = Path()
                    crack.move(to: CGPoint(x: center.x + cos(angle) * radius * 0.07, y: center.y + sin(angle) * radius * 0.07))
                    crack.addLine(to: CGPoint(x: center.x + cos(angle + 0.1) * radius * 0.53, y: center.y + sin(angle + 0.1) * radius * 0.53))
                    crack.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
                    grain.stroke(crack, with: .color(.black.opacity(0.65)), lineWidth: max(0.5, w * 0.002))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct DemoBadge: View {
    var body: some View {
        Text("本機音樂").font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
    }
}

struct TrackRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LibraryModel.self) private var model
    var track: Track
    var collection: [Track]? = nil
    var showArtwork = true
    var index: Int? = nil

    private var selected: Bool { model.currentID == track.id }

    var body: some View {
        HStack(spacing: 8) {
            Button { model.select(track, from: collection) } label: {
                HStack(spacing: 14) {
                    if let index {
                        Group {
                            if selected && model.isPlaying {
                                Image(systemName: "chart.bar.fill").font(.system(size: 21, weight: .regular))
                            } else { Text(String(format: "%02d", index + 1)).font(.inter(.subheadline)) }
                        }
                        .foregroundStyle(Color("PrimaryText")).frame(width: 28)
                        .accessibilityHidden(true)
                    } else if showArtwork && !typeSize.isAccessibilitySize {
                        TrackArtwork(track: track, cornerRadius: 10).frame(width: 46, height: 46)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(track.title).font(.inter(.subheadline, weight: .semibold))
                            .foregroundStyle(Color("PrimaryText")).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        Text(track.artist + " · " + track.timeLabel)
                            .font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12).padding(.horizontal, index == nil ? 0 : 8)
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                .background {
                    if selected, index != nil {
                        RoundedRectangle(cornerRadius: 13).fill(Color("Surface")).padding(.trailing, 36)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(QuietPressStyle())
            .accessibilityLabel("\(track.title)，\(track.artist)，\(track.timeLabel)")
            .accessibilityHint("播放歌曲")
            Menu {
                Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                       systemImage: model.favorites.contains(track.id) ? "heart.slash" : "heart") { model.toggleFavorite(track) }
                Button("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward") { model.playNext(track) }
                if !model.playlists.isEmpty {
                    Menu("加入播放清單", systemImage: "text.badge.plus") {
                        ForEach(model.playlists) { playlist in
                            Button(playlist.title) { model.add(track, to: playlist.id) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 19))
                    .foregroundStyle(Color("SecondaryText")).frame(width: 44, height: 44)
            }
            .accessibilityLabel("\(track.title) 的更多選項")
        }
    }
}
