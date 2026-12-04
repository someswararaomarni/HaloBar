// Joins folders of PNG frames into one labelled H.264 video.
//   swift scripts/frames-to-video.swift <out.mp4> <fps> "<label>|<dir>|<crop-top-fraction>|<crop-height-fraction>" ...
import AVFoundation
import AppKit

let a = CommandLine.arguments
let out = URL(fileURLWithPath: a[1]), fps = Int32(a[2])!
let W = 720, H = 480, bar = 56
try? FileManager.default.removeItem(at: out)
let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 2_500_000],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
var frame: Int64 = 0

func render(_ img: CGImage, label: String, top: Double, height: Double) {
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    guard let buf = pb else { return }
    CVPixelBufferLockBaseAddress(buf, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buf), width: W, height: H, bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(buf), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
    ctx.setFillColor(CGColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    // Crop the interesting part of the frame, then fit it under the label bar.
    let cropY = Int(Double(img.height) * top), cropH = Int(Double(img.height) * height)
    let src = img.cropping(to: CGRect(x: 0, y: cropY, width: img.width, height: cropH)) ?? img
    let area = CGRect(x: 0, y: 0, width: W, height: H - bar).insetBy(dx: 16, dy: 12)
    let s = min(area.width / CGFloat(src.width), area.height / CGFloat(src.height))
    let w = CGFloat(src.width) * s, h = CGFloat(src.height) * s
    ctx.interpolationQuality = .high
    ctx.draw(src, in: CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h))
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ns
    (label as NSString).draw(at: NSPoint(x: 24, y: H - bar + 16), withAttributes: [
        .font: NSFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: NSColor(white: 0.15, alpha: 1)])
    NSGraphicsContext.restoreGraphicsState()
    CVPixelBufferUnlockBaseAddress(buf, [])
    while !input.isReadyForMoreMediaData { usleep(2000) }
    adaptor.append(buf, withPresentationTime: CMTime(value: frame, timescale: fps))
    frame += 1
}

for spec in a.dropFirst(3) {
    let parts = spec.split(separator: "|").map(String.init)
    let dir = parts[1], top = Double(parts[2])!, height = Double(parts[3])!
    let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
    for f in files {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(dir)/\(f)") as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
        render(img, label: parts[0], top: top, height: height)
    }
}
input.markAsFinished()
let sem = DispatchSemaphore(value: 0)
writer.finishWriting { sem.signal() }
sem.wait()
let bytes = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int) ?? 0
print("wrote \(out.lastPathComponent): \(frame) frames, \(bytes / 1024) KB")
