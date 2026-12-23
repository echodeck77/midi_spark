import AppKit
import ImageIO
// upright <in.png> <out.png> [x y w h]: the screen the right way up, opaque, no orientation tag (App Store Connect refuses alpha), optionally cropped. Pixels are not scaled.
let a = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!
let raw = CGImageSourceCreateImageAtIndex(src, 0, nil)!
var im = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: max(raw.width, raw.height)] as CFDictionary)!
if a.count > 6 { im = im.cropping(to: CGRect(x: Int(a[3])!, y: Int(a[4])!, width: Int(a[5])!, height: Int(a[6])!))! }
let c = CGContext(data: nil, width: im.width, height: im.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d); print(a[2].split(separator: "/").last!, im.width, im.height)
