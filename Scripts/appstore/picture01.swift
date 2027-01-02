import AppKit
// Picture 01: the app's real page in Paul's design (his headline, background and device stay as they are).
//   capture.sh <Fourfold.app> overview, pick a moment, then:  swiftc -O picture01.swift -o p01 && ./p01 <Design/AppStore/screenshots/01-overview.png> <the moment.png> <out.png>
// The design's device is 2418 x 1444 pixels at (167, 568) with corners of about 84; its ground is the page's own #0D0E12, so the page needs no edge. The page is found in the shot by that ground; its last rows (empty ground) fall below the device.
let a = CommandLine.arguments
func rep(_ p: String) -> NSBitmapImageRep { NSImage(contentsOfFile: p)!.representations[0] as! NSBitmapImageRep }
let base = rep(a[1]), shot = rep(a[2])
func ground(_ x: Int, _ y: Int) -> Bool { let c = shot.colorAt(x: x, y: y)!; return Int(c.redComponent * 255 + 0.5) == 13 && Int(c.greenComponent * 255 + 0.5) == 14 && Int(c.blueComponent * 255 + 0.5) == 18 }
let mid = shot.pixelsWide / 2
var top = 100; while !ground(mid, top) { top += 1 }                    // the page begins under the transport bar
var left = 0; while !ground(left, top + 700) { left += 1 }
var right = shot.pixelsWide - 1; while !ground(right, top + 700) { right -= 1 }
let device = CGRect(x: 167, y: 568, width: 2418, height: 1444), w = right - left + 1
print("page at \(left),\(top), \(w) wide")
guard w > 2380, w <= 2418 else { print("the page should be 2390 wide: see steps/overview.txt"); exit(1) }
let page = shot.cgImage!.cropping(to: CGRect(x: left, y: top, width: w, height: 1444))!
let W = base.pixelsWide, H = base.pixelsHigh
let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: base.cgImage!.colorSpace!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func up(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: CGFloat(H) - r.maxY, width: r.width, height: r.height) }
c.draw(base.cgImage!, in: CGRect(x: 0, y: 0, width: W, height: H))
c.addPath(CGPath(roundedRect: up(device.insetBy(dx: 2, dy: 2)), cornerWidth: 90, cornerHeight: 90, transform: nil)); c.clip()
c.setFillColor(CGColor(colorSpace: base.cgImage!.colorSpace!, components: [13 / 255, 14 / 255, 18 / 255, 1])!); c.fill(up(device))
c.interpolationQuality = .none; c.draw(page, in: up(CGRect(x: 167 + (2418 - w) / 2, y: 568, width: w, height: 1444)))      // pixel for pixel
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3]))
