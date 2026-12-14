import AppKit
let set = URL(fileURLWithPath: "build/CodeLoop.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let context = NSGraphicsContext.current!.cgContext
        context.scaleBy(x: Double(pixels)/1024, y: Double(pixels)/1024)
        let square = NSBezierPath(roundedRect: NSRect(x: 90, y: 90, width: 844, height: 844),
                                  xRadius: 190, yRadius: 190)
        NSGradient(starting: NSColor(srgbRed: 0.12, green: 0.53, blue: 1, alpha: 1),
                   ending: NSColor(srgbRed: 0.32, green: 0.2, blue: 0.86, alpha: 1))!
            .draw(in: square, angle: -60)
        NSColor.white.setStroke()
        for points: [NSPoint] in [
            [.init(x: 371, y: 674), .init(x: 210, y: 512), .init(x: 371, y: 350)],
            [.init(x: 653, y: 674), .init(x: 814, y: 512), .init(x: 653, y: 350)],
            [.init(x: 576, y: 730), .init(x: 448, y: 294)]
        ] {
            let path = NSBezierPath()
            path.lineWidth = 68
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: points[0])
            for point in points.dropFirst() { path.line(to: point) }
            path.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(name))
    }
}

func chunk(_ key: String, _ data: Data) -> Data {
    var length = UInt32(data.count + 8).bigEndian
    return Data(key.utf8) + withUnsafeBytes(of: &length) { Data($0) } + data
}
var chunks = Data()
for (key, name) in [("icp4","16x16"), ("icp5","32x32"), ("icp6","32x32@2x"),
                    ("ic07","128x128"), ("ic08","256x256"), ("ic09","512x512"), ("ic10","512x512@2x"),
                    ("ic11","16x16@2x"), ("ic12","32x32@2x"), ("ic13","128x128@2x"), ("ic14","256x256@2x")] {
    chunks += chunk(key, try Data(contentsOf: set.appendingPathComponent("icon_\(name).png")))
}
try chunk("icns", chunks).write(to: set.deletingLastPathComponent().appendingPathComponent("CodeLoop.icns"))
