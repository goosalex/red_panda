// Renders text blocks to transparent PNGs with Core Text, so every script
// (Japanese, right-to-left Arabic) is shaped correctly.
// Usage: swift tool/store_art/render_text.swift jobs.json
// jobs.json: [{"text", "out", "size", "weight" ("heavy"|"semibold"|"regular"),
//              "color": [r,g,b,a], "width", "align" ("center"|"natural"), "rtl"}]
import AppKit
import CoreText
import Foundation

struct Job: Decodable {
    let text: String
    let out: String
    let size: Double
    let weight: String
    let color: [Double]
    let width: Double
    let rtl: Bool?
}

let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let jobs = try JSONDecoder().decode([Job].self, from: data)

for job in jobs {
    let weight: NSFont.Weight = job.weight == "heavy" ? .heavy : job.weight == "semibold" ? .semibold : .regular
    var font = NSFont.systemFont(ofSize: job.size, weight: weight)
    if let rounded = font.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: rounded, size: job.size) {
        font = f
    }
    let para = NSMutableParagraphStyle()
    para.alignment = .center
    para.lineBreakMode = .byWordWrapping
    para.lineHeightMultiple = 1.04
    para.baseWritingDirection = (job.rtl ?? false) ? .rightToLeft : .leftToRight
    let c = job.color
    let attr = NSAttributedString(string: job.text, attributes: [
        .font: font,
        .foregroundColor: NSColor(srgbRed: c[0] / 255, green: c[1] / 255, blue: c[2] / 255, alpha: c[3] / 255),
        .paragraphStyle: para,
    ])
    let setter = CTFramesetterCreateWithAttributedString(attr)
    let fit = CTFramesetterSuggestFrameSizeWithConstraints(
        setter, CFRange(location: 0, length: 0), nil,
        CGSize(width: job.width, height: .greatestFiniteMagnitude), nil)
    let w = Int(job.width), h = Int(ceil(fit.height)) + 8
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0),
                                         CGPath(rect: CGRect(x: 0, y: 4, width: CGFloat(w), height: CGFloat(h - 8)), transform: nil), nil)
    CTFrameDraw(frame, ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: job.out))
}
print("rendered \(jobs.count) text blocks")
