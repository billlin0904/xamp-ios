#!/usr/bin/env swift
// Export the existing XAMP 2 PNG as a transparent Icon Composer foreground.
// Never bake an opaque background into the logo.
import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let resources = root.appendingPathComponent("XampIOS/Resources")
let source = resources.appendingPathComponent("Assets.xcassets/BrandLogo.imageset/xamp-logo.png")
let output = resources.appendingPathComponent("XampGlass.icon/Assets/xamp-logo.png")
guard let logo = NSImage(contentsOf: source),
      let image = logo.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                              bytesPerRow: 4096, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Unable to open the XAMP 2 logo")
}
let rect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
context.clear(rect)
context.interpolationQuality = .high
context.draw(image, in: rect)
guard let foreground = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Unable to create transparent foreground")
}
CGImageDestinationAddImage(destination, foreground, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Unable to export foreground") }
print("Exported XAMP 2 foreground: 1024x1024 RGBA, transparent background")
