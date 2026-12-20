import AppKit

// Reuse the same vector mark at sidebar, welcome and Dock sizes.
final class Mark: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) { Self.drawLayers(in: bounds) }
    static func drawLayers(in rect: NSRect) {
        let unit = rect.width / 32
        func stroke(_ points: [(CGFloat, CGFloat)], color: Int, filled: Bool = false) {
            let path = NSBezierPath()
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            path.lineWidth = unit * 2.6
            for (index, p) in points.enumerated() {
                let pt = NSPoint(x: rect.minX + p.0 * unit, y: rect.minY + p.1 * unit)
                if index == 0 { path.move(to: pt) } else { path.line(to: pt) }
            }
            if filled {
                path.close()
                NSColor(0x5373dc).setFill()
                path.fill()
            }
            NSColor(color).setStroke()
            path.stroke()
        }
        stroke([(3,22),(16,29),(29,22)], color: 0x6483ed)
        stroke([(3,16),(16,23),(29,16)], color: 0x859fff)
        stroke([(16,3),(3,10),(16,17),(29,10)], color: 0x8ecfff, filled: true)
    }
}
