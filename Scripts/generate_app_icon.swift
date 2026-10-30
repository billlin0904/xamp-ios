#!/usr/bin/env swift
// Package the unmodified XAMP 2 logo into opaque iOS app-icon assets.
// AppKit performs ordinary asset export; the original brand PNG stays intact.
import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let assets = root.appendingPathComponent("XampIOS/Resources/Assets.xcassets")
let source = assets.appendingPathComponent("BrandLogo.imageset/xamp-logo.png")
let output = assets.appendingPathComponent("AppIcon.appiconset")
guard let logo = NSImage(contentsOf: source) else { fatalError("Missing XAMP 2 logo") }
guard let logoImage = logo.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { fatalError("Invalid logo image") }
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let variants: [(String, NSColor)] = [
    ("xamp2-icon.png", .white),
    ("xamp2-icon-dark.png", NSColor(srgbRed: 23.0 / 255, green: 28.0 / 255, blue: 38.0 / 255, alpha: 1))
]
for (filename, background) in variants {
    // Core Graphics supports RGBX drawing; ImageIO omits the unused byte when
    // exporting PNG, so the resulting iOS icon has no alpha channel.
    guard let context = CGContext(data: nil, width: 1024, height: 1024,
                                  bitsPerComponent: 8, bytesPerRow: 1024 * 4,
                                  space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
          let fillColor = background.usingColorSpace(.sRGB)?.cgColor else {
        fatalError("Unable to create icon bitmap")
    }
    context.interpolationQuality = .high
    let rect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    context.setFillColor(fillColor)
    context.fill(rect)
    context.draw(logoImage, in: rect)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(output.appendingPathComponent(filename) as CFURL,
                                                            UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Unable to export icon PNG")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Unable to write icon PNG") }
    print("Exported \(filename): 1024×1024 RGB, no alpha")
}
