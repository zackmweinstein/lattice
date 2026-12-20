import AppKit

extension NSColor {
    convenience init(_ hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    static let side = NSColor(0x19191a), canvas = NSColor(0x222224), panel = NSColor(0x1d1d1f)
    static let edge = NSColor(0x3b3b3e), tile = NSColor(0x333336), focus = NSColor(0x294762)
    static let ink = NSColor(0xeeeeef), soft = NSColor(0xbababf), dim = NSColor(0xa0a0a7)
    static let sky = NSColor(0x8abaff), blue = NSColor(0x79adff), night = NSColor(0x0c2242)
    static let stripe = NSColor(0x272729)
    static let mint = NSColor(0x76ddc2)
}

func symbol(_ name: String, _ size: CGFloat = 14, _ weight: NSFont.Weight = .regular) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: weight))
}

func icon(_ name: String, _ size: CGFloat = 14, _ color: NSColor = .soft) -> NSImageView {
    let v = NSImageView()
    v.image = symbol(name, size)
    v.contentTintColor = color
    return v
}

func label(_ text: String, _ size: CGFloat = 13, _ color: NSColor = .ink,
           _ weight: NSFont.Weight = .regular) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    field.maximumNumberOfLines = 1
    return field
}

extension NSView {
    func paint(_ color: NSColor, radius: CGFloat = 0, border: NSColor? = nil) {
        wantsLayer = true
        layer?.backgroundColor = color.cgColor
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.borderColor = border?.cgColor
        layer?.borderWidth = border == nil ? 0 : 1
    }
    func add(_ views: NSView...) { views.forEach(addSubview) }
    func place(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        let next = NSRect(x: x, y: y, width: max(0, w), height: max(0, h)).integral
        if frame != next { frame = next }
    }
    var width: CGFloat { bounds.width }
    var height: CGFloat { bounds.height }
}

class Canvas: NSView {
    override var isFlipped: Bool { true }
    init(_ color: NSColor = .clear) {
        super.init(frame: .zero)
        if color != .clear { paint(color) }
    }
    required init?(coder: NSCoder) { fatalError() }
}

func scroller(_ content: NSView, color: NSColor = .clear) -> NSScrollView {
    let v = NSScrollView()
    v.borderType = .noBorder
    v.hasVerticalScroller = true
    v.autohidesScrollers = true
    v.scrollerStyle = .overlay
    v.drawsBackground = color != .clear
    v.backgroundColor = color
    v.documentView = content
    return v
}

// Flat controls use AppKit's keyboard, mouse tracking and accessibility behavior.
class Button: NSButton {
    var run: ((Button) -> Void)?
    private let base: NSColor
    private var tracking: NSTrackingArea?

    init(_ title: String, _ glyph: String? = nil, color: NSColor = .soft,
         fill: NSColor = .clear, size: CGFloat = 13, iconSize: CGFloat = 14,
         hint: String? = nil, action: ((Button) -> Void)? = nil) {
        base = fill
        run = action
        super.init(frame: .zero)
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .none
        font = .systemFont(ofSize: size, weight: .medium)
        self.title = title
        contentTintColor = color
        if let glyph {
            image = symbol(glyph, iconSize, .medium)
            imagePosition = title.isEmpty ? .imageOnly : .imageLeading
            imageHugsTitle = true
        }
        lineBreakMode = .byTruncatingTail
        toolTip = hint
        setAccessibilityLabel(title.isEmpty ? hint : title)
        paint(fill, radius: 8)
        target = self
        self.action = #selector(invoke)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func invoke() { run?(self) }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event: NSEvent) { if isEnabled { layer?.backgroundColor = (base == .clear ? NSColor.tile : base.blended(withFraction: 0.09, of: .white)!).cgColor } }
    override func mouseExited(with event: NSEvent) { layer?.backgroundColor = base.cgColor }
}

final class MenuAction: NSMenuItem {
    let block: () -> Void
    init(_ title: String, _ glyph: String?, _ block: @escaping () -> Void) {
        self.block = block
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        if let glyph { image = symbol(glyph, 13) }
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { block() }
}
extension NSMenu {
    @discardableResult func add(_ title: String, _ glyph: String? = nil, _ block: @escaping () -> Void) -> NSMenuItem {
        let item = MenuAction(title, glyph, block)
        addItem(item)
        return item
    }
    func child(_ title: String, _ glyph: String? = nil) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let glyph { item.image = symbol(glyph, 13) }
        let menu = NSMenu(title: title)
        item.submenu = menu
        addItem(item)
        return menu
    }
    func show(at view: NSView) {
        popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.height + 4 : -4), in: view)
    }
}

func textArea(editable: Bool = true, size: CGFloat = 13) -> NSTextView {
    let text = NSTextView(frame: .zero)
    text.isRichText = false
    text.isEditable = editable
    text.isSelectable = true
    text.allowsUndo = true
    text.isAutomaticQuoteSubstitutionEnabled = false
    text.isAutomaticDashSubstitutionEnabled = false
    text.isAutomaticTextReplacementEnabled = false
    text.font = .systemFont(ofSize: size)
    text.textColor = .ink
    text.insertionPointColor = .sky
    text.drawsBackground = false
    text.textContainerInset = NSSize(width: 6, height: 9)
    text.isHorizontallyResizable = false
    text.isVerticallyResizable = true
    text.autoresizingMask = [.width]
    text.textContainer?.widthTracksTextView = true
    return text
}
