import AppKit

// Approved magnetic-tile artwork. Geometry and colors match the selected A candidate.
let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconsetDirectory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: iconsetDirectory, withIntermediateDirectories: true)
var renderScale: CGFloat = 1

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func rounded(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}
func gradient(_ path: NSBezierPath, _ colors: [NSColor], angle: CGFloat = 90) {
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSGradient(colors: colors)!.draw(in: path.bounds, angle: angle)
    NSGraphicsContext.restoreGraphicsState()
}
func shadow(_ path: NSBezierPath, opacity: CGFloat, blur: CGFloat, offset: NSSize) {
    NSGraphicsContext.saveGraphicsState()
    let cast = NSShadow()
    cast.shadowColor = NSColor.black.withAlphaComponent(opacity)
    cast.shadowBlurRadius = blur * renderScale
    cast.shadowOffset = NSSize(width: offset.width * renderScale, height: offset.height * renderScale)
    cast.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
}
func magneticTiles() {
    let tile = rounded(NSRect(x: 80, y: 80, width: 864, height: 864), radius: 188)
    gradient(tile, [color(0xDFDFD8), color(0xFBFAF6)])
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    NSColor.white.withAlphaComponent(0.10).setStroke()
    tile.lineWidth = 4
    tile.stroke()
    NSGraphicsContext.restoreGraphicsState()

    func slab(_ rect: NSRect, face: [NSColor], edge: NSColor, cast: CGFloat) {
        let body = rounded(rect.offsetBy(dx: 0, dy: -18), radius: 88)
        shadow(body, opacity: cast, blur: 28, offset: NSSize(width: 2, height: -18))
        edge.setFill()
        body.fill()
        gradient(rounded(rect, radius: 88), face, angle: 70)
    }
    slab(NSRect(x: 244, y: 362, width: 376, height: 458),
         face: [color(0x37499C), color(0x6979D4)], edge: color(0x293B83), cast: 0.17)
    slab(NSRect(x: 420, y: 218, width: 376, height: 458),
         face: [color(0x2055CE), color(0x4697FF)], edge: color(0x1544AB), cast: 0.24)
}
func render(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let transform = NSAffineTransform()
    renderScale = CGFloat(pixels) / 1024
    transform.scale(by: renderScale)
    transform.concat()
    rounded(NSRect(x: 80, y: 80, width: 864, height: 864), radius: 188).addClip()
    magneticTiles()
    NSGraphicsContext.current?.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

let sizes = [16, 32, 64, 128, 256, 512, 1024]
let images = Dictionary(uniqueKeysWithValues: sizes.map { ($0, render(pixels: $0)) })
try images[1024]!.write(to: outputDirectory.appendingPathComponent("AppToggle-1024.png"))
try images[256]!.write(to: outputDirectory.appendingPathComponent("AppToggle-preview-256.png"))
let representations: [(String, String?, String, Int)] = [
    ("is32", "s8mk", "icon_16x16", 16), ("ic11", nil, "icon_16x16@2x", 32),
    ("il32", "l8mk", "icon_32x32", 32), ("ic12", nil, "icon_32x32@2x", 64),
    ("it32", "t8mk", "icon_128x128", 128), ("ic13", nil, "icon_128x128@2x", 256),
    ("ic08", nil, "icon_256x256", 256), ("ic14", nil, "icon_256x256@2x", 512),
    ("ic09", nil, "icon_512x512", 512), ("ic10", nil, "icon_512x512@2x", 1024)
]
func appendLength(_ count: Int, to data: inout Data) {
    var value = UInt32(count).bigEndian
    withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
}
func appendChunk(_ type: String, _ payload: Data, to data: inout Data) {
    data.append(contentsOf: type.utf8)
    appendLength(8 + payload.count, to: &data)
    data.append(payload)
}
func legacyBitmap(_ png: Data, pixels: Int) -> (Data, Data) {
    let bitmap = NSBitmapImageRep(data: png)!
    precondition(bitmap.bitsPerSample == 8 && bitmap.samplesPerPixel == 4 && !bitmap.isPlanar
        && bitmap.bitmapFormat.contains(.alphaNonpremultiplied) && !bitmap.bitmapFormat.contains(.alphaFirst))
    let source = bitmap.bitmapData!
    let count = pixels * pixels
    var rgb = Data()
    if pixels == 128 { rgb.append(contentsOf: [0, 0, 0, 0]) }
    // ICNS literal RLE packets: one channel at a time, 1...128 samples per packet.
    for channel in 0..<3 {
        var start = 0
        while start < count {
            let length = min(128, count - start)
            rgb.append(UInt8(length - 1))
            for pixel in start..<start + length {
                rgb.append(source[(pixel / pixels) * bitmap.bytesPerRow + (pixel % pixels) * 4 + channel])
            }
            start += length
        }
    }
    var alpha = Data(capacity: count)
    for y in 0..<pixels {
        for x in 0..<pixels { alpha.append(source[y * bitmap.bytesPerRow + x * 4 + 3]) }
    }
    return (rgb, alpha)
}
// Keep straight RGB and alpha separate for legacy slots; high-DPI slots keep PNG bytes.
var icon = Data("icns".utf8)
appendLength(0, to: &icon)
for (type, mask, name, pixels) in representations {
    let png = images[pixels]!
    try png.write(to: iconsetDirectory.appendingPathComponent(name + ".png"))
    if let mask {
        let (rgb, alpha) = legacyBitmap(png, pixels: pixels)
        appendChunk(type, rgb, to: &icon)
        appendChunk(mask, alpha, to: &icon)
    } else {
        appendChunk(type, png, to: &icon)
    }
}
var length = UInt32(icon.count).bigEndian
withUnsafeBytes(of: &length) { icon.replaceSubrange(4..<8, with: $0) }
try icon.write(to: outputDirectory.appendingPathComponent("AppToggle.icns"))
