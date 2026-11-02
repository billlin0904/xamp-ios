import UIKit

struct ArtworkRGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func mixed(with other: Self, amount: Double) -> Self {
        Self(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount, blue: blue + (other.blue - blue) * amount)
    }

    /// Bound brightness without losing the hue of the actual cover.
    func toned(to target: Double) -> Self {
        let destination = target > luminance ? Self(red: 1, green: 1, blue: 1) : Self(red: 0, green: 0, blue: 0)
        var low = 0.0, high = 1.0
        for _ in 0..<18 {
            let middle = (low + high) / 2
            let value = mixed(with: destination, amount: middle).luminance
            if (value < target) == (luminance < target) { low = middle } else { high = middle }
        }
        return mixed(with: destination, amount: (low + high) / 2)
    }
}

struct ArtworkPalette: Equatable, Sendable {
    let primary: ArtworkRGB
    let secondary: ArtworkRGB

    static func extract(from image: CGImage) -> Self? {
        let side = 40
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let success = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard success else { return nil }
        struct Bucket { var count = 0; var red = 0.0; var green = 0.0; var blue = 0.0 }
        var buckets: [Int: Bucket] = [:]
        for offset in stride(from: 0, to: pixels.count, by: 4) where pixels[offset + 3] > 127 {
            let alpha = Double(pixels[offset + 3]) / 255
            let r = min(1, Double(pixels[offset]) / 255 / alpha)
            let g = min(1, Double(pixels[offset + 1]) / 255 / alpha)
            let b = min(1, Double(pixels[offset + 2]) / 255 / alpha)
            let key = (Int(r * 15) << 8) | (Int(g * 15) << 4) | Int(b * 15)
            var bucket = buckets[key] ?? Bucket()
            bucket.count += 1; bucket.red += r; bucket.green += g; bucket.blue += b
            buckets[key] = bucket
        }
        struct Ranked { let key: Int; let color: ArtworkRGB; let score: Double }
        var ranked: [Ranked] = []
        for (key, bucket) in buckets {
            let count = Double(bucket.count)
            let color = ArtworkRGB(red: bucket.red / count, green: bucket.green / count, blue: bucket.blue / count)
            let maximum = max(color.red, max(color.green, color.blue))
            let minimum = min(color.red, min(color.green, color.blue))
            ranked.append(Ranked(key: key, color: color, score: count * (0.3 + maximum - minimum)))
        }
        ranked.sort { $0.score == $1.score ? $0.key < $1.key : $0.score > $1.score }
        guard let primary = ranked.first?.color else { return nil }
        let secondary = ranked.first {
            let red = $0.color.red - primary.red
            let green = $0.color.green - primary.green
            let blue = $0.color.blue - primary.blue
            return red * red + green * green + blue * blue > 0.08
        }?.color ?? primary
        return Self(primary: primary, secondary: secondary)
    }
}
