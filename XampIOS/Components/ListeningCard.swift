import SwiftUI

struct CollectionHeader: View {
    var title: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.inter(.title2, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
        }
    }
}

struct QuietPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.65 : 1)
    }
}

struct ListeningCard: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var track: Track

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("接著聽", systemImage: "headphones")
                .font(.inter(.subheadline, weight: .semibold))
                .foregroundStyle(Color("SecondaryText"))
            HStack(alignment: .center, spacing: 16) {
                if !typeSize.isAccessibilitySize {
                    ArtworkView(style: track.artwork, cornerRadius: 12)
                        .frame(width: 88, height: 88)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(track.title).font(.inter(.title3, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                    Text(track.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                    Text(track.format).font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                }
                Spacer(minLength: 0)
            }
            Button {
                model.showPlayer = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").accessibilityHidden(true)
                    Text("開啟播放頁")
                    Spacer()
                    Image(systemName: "arrow.up.right").accessibilityHidden(true)
                }
                .font(.inter(.subheadline, weight: .semibold))
                .frame(minHeight: 44)
            }
            .buttonStyle(QuietPressStyle())
            .foregroundStyle(Color.accentColor)
            .accessibilityIdentifier("continueListening")
        }
        .padding(20)
        .background(Color("Surface"), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(Color.accentColor.opacity(0.18), lineWidth: 1)
        }
    }
}
