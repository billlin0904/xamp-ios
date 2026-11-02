import SwiftUI

enum AppTextSizeMode: String {
    case design, system
}

private struct AppTextSizeModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var systemSize
    var mode: AppTextSizeMode

    func body(content: Content) -> some View {
        // The reference layout uses iOS's standard Large category. Following the
        // device remains opt-in, so accessibility settings are never changed globally.
        content.dynamicTypeSize(mode == .system ? systemSize : .large)
    }
}

extension View {
    func appTextSize(_ mode: AppTextSizeMode) -> some View {
        modifier(AppTextSizeModifier(mode: mode))
    }
}

extension Font {
    static func inter(_ style: TextStyle = .body, weight: Weight = .regular) -> Font {
        let size: CGFloat
        switch style {
        case .largeTitle: size = 34
        case .title: size = 28
        case .title2: size = 24
        case .title3: size = 20
        case .headline: size = 17
        case .subheadline: size = 15
        case .footnote: size = 13
        case .caption: size = 12
        case .caption2: size = 11
        default: size = 17
        }
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "Inter-Bold"
        case .semibold: name = "Inter-SemiBold"
        case .medium: name = "Inter-Medium"
        default: name = "Inter-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }
}

struct MonochromeTabBar: View {
    var vertical = false
    var compact = false
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    private let tabs: [(MusicTab, String, String, String)] = [
        (.home, "Home", "house", "首頁"),
        (.search, "Search", "magnifyingglass", "搜尋"),
        (.library, "Library", "square.stack", "音樂庫"),
        (.hotlist, "Hotlist", "flame", "收藏與播放清單"),
        (.settings, "Settings", "gearshape", "設定")
    ]

    var body: some View {
        (vertical ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 0))) {
            if vertical { Spacer(minLength: 0) }
            ForEach(tabs, id: \.0) { tab, label, symbol, accessibilityName in
                let selected = model.selectedTab == tab
                Button {
                    model.showPlayer = false
                    model.selectedTab = tab
                } label: {
                    VStack(spacing: compact ? 3 : 7) {
                        if tab == .library {
                            ZStack {
                                Image(systemName: selected ? "rectangle.stack.fill" : "rectangle.stack")
                                    .font(.system(size: 23, weight: .regular))
                                Image(systemName: "music.note").font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(selected ? Color("Canvas") : Color("SecondaryText"))
                                    .offset(y: 2)
                            }
                            .frame(height: 26)
                        } else {
                            Image(systemName: selected && tab != .search ? symbol + ".fill" : symbol)
                                .font(.system(size: 23, weight: .regular)).frame(height: 26)
                        }
                        Text(label).font(.inter(.caption2, weight: selected ? .semibold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(Color(selected ? "PrimaryText" : "SecondaryText"))
                    .frame(maxWidth: .infinity, minHeight: compact ? 48 : 62)
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuietPressStyle())
                .accessibilityLabel(accessibilityName)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("tab-" + label.lowercased())
            }
            if vertical { Spacer(minLength: 0) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .padding(.top, compact ? 2 : 8)
        .padding(.bottom, vertical ? 8 : 0)
        .background(Color("Canvas"), in: UnevenRoundedRectangle(topLeadingRadius: vertical ? 0 : 20, topTrailingRadius: vertical ? 0 : 20))
    }
}

struct RoundTransportButton: View {
    var isPlaying: Bool
    var size: CGFloat = 72
    var action: () -> Void
    var body: some View {
        Button(isPlaying ? "暫停" : "播放", systemImage: isPlaying ? "pause.fill" : "play.fill", action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: size * 0.27, weight: .semibold))
            .foregroundStyle(Color("OnAccent"))
            .frame(width: size, height: size)
            .background(Color("PrimaryText"), in: Circle())
            .shadow(color: .black.opacity(0.13), radius: 16, y: 10)
            .buttonStyle(QuietPressStyle())
    }
}

/// Retains a shared background API for the collection screens, now strictly solid.
struct FrostedBackground: View {
    var body: some View { Color("Canvas").ignoresSafeArea() }
}
