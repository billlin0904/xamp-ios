import SwiftUI

/// One cached, downsampled cover per song; playback ticks do not decode or blur new bitmaps.
struct PlayerArtworkBackground: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var track: Track?
    @State private var image: UIImage?
    @State private var palette: ArtworkPalette?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("Canvas")
                if !reduceTransparency, let image, let palette {
                    let colors = [palette.primary, palette.secondary, palette.primary.mixed(with: palette.secondary, amount: 0.45)]
                        .map { color($0.toned(to: scheme == .dark ? 0.075 : 0.86)) }
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(uiImage: image)
                        .resizable().scaledToFill()
                        .frame(width: geometry.size.width + 100, height: geometry.size.height + 100)
                        .clipped().blur(radius: 45, opaque: true)
                        .blendMode(.softLight).opacity(0.10)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                    // Palette brightness is bounded; a strong mask is reserved for increased contrast.
                    Color("Canvas").opacity(contrast == .increased ? 0.65 : 0.03)
                }
            }
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: track?.id) {
            image = nil
            palette = nil
            guard let track, let url = model.audioURL(for: track) else { return }
            let cover = await AlbumArtworkCache.shared.image(for: url)
            guard !Task.isCancelled else { return }
            image = cover
            palette = cover?.cgImage.flatMap { ArtworkPalette.extract(from: $0) }
        }
    }

    private func color(_ rgb: ArtworkRGB) -> Color { Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: 1) }
}
