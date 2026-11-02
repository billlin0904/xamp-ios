import Foundation

/// Derive layout from this window's usable space. A fold/resize can change it
/// without an orientation or device-type change.
struct AdaptiveMusicLayout {
    let size: CGSize
    let accessibilityText: Bool
    var usesNavigationRail: Bool { size.width >= 760 && size.height >= 500 }
    var usesPlayerColumns: Bool {
        !accessibilityText && size.height >= 240 &&
            (size.width >= 760 || (size.width >= 600 && size.height < 500))
    }
    var usesLyricsColumns: Bool { usesPlayerColumns && size.width >= 760 && size.height >= 560 }
    var compactNavigation: Bool { size.height < 500 }
    var compactPlayer: Bool { size.height < 620 }
    var playerMaxWidth: CGFloat { 1200 }
    var playerGutter: CGFloat { size.width >= 1000 ? 40 : 20 }
    var playerColumnSpacing: CGFloat { size.width >= 1000 ? 56 : 24 }
    var playerContentWidth: CGFloat { min(playerMaxWidth, size.width) - playerGutter * 2 }
    var sideArtworkSize: CGFloat {
        max(80, min(560, (playerContentWidth - playerColumnSpacing) * 0.52, size.height - 120))
    }
    var playerDetailsWidth: CGFloat { min(480, playerContentWidth - playerColumnSpacing - sideArtworkSize) }
    var lyricsPlayerWidth: CGFloat { min(440, (playerContentWidth - playerColumnSpacing) * 0.45) }
    var lyricsArtworkSize: CGFloat { max(80, min(lyricsPlayerWidth, size.height - 360)) }
}
