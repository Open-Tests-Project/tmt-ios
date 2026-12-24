//
//  strip-alpha.swift
//
//  App Store Connect rejects screenshots with an alpha channel. Usage:
//  swift scripts/strip-alpha.swift image.png [...]
//
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
// Redraw each PNG onto an opaque white RGB canvas and save it as PNG without alpha.
for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("skip \(path)"); continue }
    let cs = img.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: img.width, height: img.height))
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    let out = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, out, nil)
    print(CGImageDestinationFinalize(dest) ? "ok \(url.lastPathComponent)" : "FAIL \(path)")
}
