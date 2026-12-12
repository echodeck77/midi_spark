//  guide-crop.swift — crops one region of a screenshot to a JPEG for the user guide (Scripts/fourfold-harness/guide-crop.py drives it).
//  usage: guide-crop <in.png> <out.jpg> <x> <y> <w> <h> [maxWidthPx]     — x/y/w/h in the UPRIGHT screenshot's pixels, origin top-left.
//  A simulator capture in landscape stores portrait pixels plus a rotation tag, so the picture is read with its transform applied.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
guard a.count >= 7, let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil), let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 8192] as CFDictionary),
      let x = Double(a[3]), let y = Double(a[4]), let w = Double(a[5]), let h = Double(a[6]) else { FileHandle.standardError.write("bad arguments\n".data(using: .utf8)!); exit(1) }
let rect = CGRect(x: x, y: y, width: w, height: h).intersection(CGRect(x: 0, y: 0, width: img.width, height: img.height)).integral
guard var out = img.cropping(to: rect) else { exit(1) }
if a.count > 7, let maxW = Double(a[7]), Double(out.width) > maxW {
    let s = maxW / Double(out.width); let nw = Int(maxW), nh = Int((Double(out.height) * s).rounded())
    let ctx = CGContext(data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(out, in: CGRect(x: 0, y: 0, width: nw, height: nh))
    out = ctx.makeImage()!
}
guard let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { exit(1) }
CGImageDestinationAddImage(dst, out, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
exit(CGImageDestinationFinalize(dst) ? 0 : 1)
