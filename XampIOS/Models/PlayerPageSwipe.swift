import Foundation

enum PlayerPageSwipe {
    static func shouldCollapse(translation: CGSize) -> Bool {
        translation.height >= 96 && translation.height >= abs(translation.width) * 1.5
    }

    static func destination(showingLyrics: Bool, translation: CGSize, startX: CGFloat) -> Bool? {
        // Leave the system's leading-edge gesture and vertical lyric scrolling alone.
        guard startX >= 24, abs(translation.width) >= 64,
              abs(translation.width) >= abs(translation.height) * 1.5 else { return nil }
        if !showingLyrics, translation.width > 0 { return true }
        if showingLyrics, translation.width < 0 { return false }
        return nil
    }
}
