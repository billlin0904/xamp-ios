import Foundation

enum ArtistName {
    static func normalized(_ value: String) -> String {
        value.replacingOccurrences(of: #"坂本\s+真綾"#, with: "坂本真綾", options: .regularExpression)
    }
}
