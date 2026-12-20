import AppKit

@main struct Icon {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        var images = Data()
        func chunk(_ type: String, _ content: Data) -> Data {
            var result = Data(type.utf8)
            var length = UInt32(content.count + 8).bigEndian
            result.append(Data(bytes: &length, count: 4))
            result.append(content)
            return result
        }
        let identifiers = [16:["icp4","ic11"],32:["icp5","ic12"],128:["ic07","ic13"],256:["ic08","ic14"],512:["ic09","ic10"]]
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let width = size * scale
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                let context = NSGraphicsContext(bitmapImageRep: bitmap)!
                NSGraphicsContext.current = context
                let cg = context.cgContext
                cg.translateBy(x: 0, y: CGFloat(width))
                cg.scaleBy(x: CGFloat(width)/1024, y: -CGFloat(width)/1024)
                let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
                let box = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: -15), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
                NSColor(0x172940).setFill()
                box.fill()
                cg.restoreGState()
                NSGradient(starting: NSColor(0x263f64), ending: NSColor(0x0b1526))!.draw(in: box, angle: 75)
                box.lineWidth = 6
                NSColor(0x405a7a).setStroke()
                box.stroke()
                Mark.drawLayers(in: NSRect(x: 207, y: 207, width: 610, height: 610))
                NSGraphicsContext.current = nil
                let png = bitmap.representation(using: .png, properties: [:])!
                images.append(chunk(identifiers[size]![scale - 1], png))
            }
        }
        try chunk("icns", images).write(to: output)
    }
}
