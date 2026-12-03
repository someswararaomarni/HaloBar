// Builds an animated GIF from PNG frames: swift scripts/make-gif.swift <frames-dir> <out.gif> [width] [delay] [top-fraction]
import AppKit
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
let dir = a[1], out = a[2]
let width = a.count > 3 ? Double(a[3])! : 360
let delay = a.count > 4 ? Double(a[4])! : 0.1
let topFraction = a.count > 5 ? Double(a[5])! : 1   // keep only the top part of each frame
let files = try FileManager.default.contentsOfDirectory(atPath: dir).filter { $0.hasSuffix(".png") }.sorted()
guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.gif.identifier as CFString, files.count, nil) else { exit(1) }
CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for f in files {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(dir)/\(f)") as CFURL, nil),
          let whole = CGImageSourceCreateImageAtIndex(src, 0, nil),
          let full = whole.cropping(to: CGRect(x: 0, y: 0, width: whole.width, height: Int(Double(whole.height) * topFraction))) else { continue }
    let h = Double(full.height) * width / Double(full.width)
    let ctx = CGContext(data: nil, width: Int(width), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(full, in: CGRect(x: 0, y: 0, width: width, height: h))
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
}
print(CGImageDestinationFinalize(dest) ? "Wrote \(out) (\(files.count) frames)" : "Failed")
