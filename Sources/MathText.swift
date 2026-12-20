import AppKit

// Display only. Never expand macros, load files, or change the stored TeX.
enum MathText {
    static func render(_ text: String, font: NSFont, color: NSColor) -> NSAttributedString {
        var reader = Reader(input: text[...], color: color)
        let style = Style(font: font)
        reader.output.beginEditing()
        reader.read(style)
        reader.output.endEditing()
        return reader.output
    }

    private struct Style {
        var font: NSFont
        var offset: CGFloat = 0
        var math = false
        var upright = false
        var alphabet: [Character: Character]?

        func script(up: Bool) -> Style {
            let size = font.pointSize
            let smaller = NSFontManager.shared.convert(font, toSize: max(8, size * 0.75))
            var next = self
            next.font = smaller
            next.offset += size * (up ? 0.35 : -0.18)
            return next
        }
    }

    private static let doubleStruck = Dictionary(uniqueKeysWithValues: zip(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", "𝔸𝔹ℂ𝔻𝔼𝔽𝔾ℍ𝕀𝕁𝕂𝕃𝕄ℕ𝕆ℙℚℝ𝕊𝕋𝕌𝕍𝕎𝕏𝕐ℤ𝟘𝟙𝟚𝟛𝟜𝟝𝟞𝟟𝟠𝟡"))
    private static let script = Dictionary(uniqueKeysWithValues: zip(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ", "𝒜ℬ𝒞𝒟ℰℱ𝒢ℋℐ𝒥𝒦ℒℳ𝒩𝒪𝒫𝒬ℛ𝒮𝒯𝒰𝒱𝒲𝒳𝒴𝒵"))

    private static let symbols: [String: String] = [
        "alpha":"α", "beta":"β", "gamma":"γ", "delta":"δ", "epsilon":"ϵ", "varepsilon":"ε",
        "zeta":"ζ", "eta":"η", "theta":"θ", "vartheta":"ϑ", "iota":"ι", "kappa":"κ",
        "lambda":"λ", "mu":"μ", "nu":"ν", "xi":"ξ", "pi":"π", "rho":"ρ", "varrho":"ϱ",
        "sigma":"σ", "tau":"τ", "upsilon":"υ", "phi":"ϕ", "varphi":"φ", "chi":"χ", "psi":"ψ", "omega":"ω",
        "Gamma":"Γ", "Delta":"Δ", "Theta":"Θ", "Lambda":"Λ", "Xi":"Ξ", "Pi":"Π", "Sigma":"Σ",
        "Upsilon":"Υ", "Phi":"Φ", "Psi":"Ψ", "Omega":"Ω",
        "pm":"±", "mp":"∓", "times":"×", "cdot":"·", "otimes":"⊗", "oplus":"⊕", "propto":"∝",
        "leq":"≤", "le":"≤", "geq":"≥", "ge":"≥", "neq":"≠", "ne":"≠", "ll":"≪", "gg":"≫",
        "sim":"∼", "simeq":"≃", "approx":"≈", "equiv":"≡", "infty":"∞", "in":"∈", "notin":"∉",
        "sum":"∑", "prod":"∏", "int":"∫", "nabla":"∇", "partial":"∂", "hbar":"ℏ", "ell":"ℓ",
        "dagger":"†", "star":"⋆", "ast":"∗", "perp":"⊥", "parallel":"∥", "langle":"⟨", "rangle":"⟩",
        "uparrow":"↑", "downarrow":"↓", "rightarrow":"→", "to":"→", "leftarrow":"←", "leftrightarrow":"↔",
        "Rightarrow":"⇒", "mapsto":"↦", "dots":"…", "cdots":"⋯", "ldots":"…", "circ":"∘",
        "sin":"sin", "cos":"cos", "tan":"tan", "ln":"ln", "log":"log", "exp":"exp", "lim":"lim",
        "max":"max", "min":"min", "left":"", "right":"", "quad":" ", "qquad":"  ", "!":"",
        ",":" ", ";":" ", ":":" ", " ":" ", "%":"%", "$":"$", "#":"#", "&":"&", "_":"_", "{":"{", "}":"}"
    ]

    private struct Reader {
        var input: Substring
        let color: NSColor
        let output = NSMutableAttributedString()
        var depth = 0
        enum Invalid: Error { case markup }

        func write(_ text: String, _ style: Style) {
            if text.isEmpty { return }
            output.append(NSAttributedString(string: text, attributes: [
                .font: style.font, .foregroundColor: color, .baselineOffset: style.offset
            ]))
        }

        mutating func read(_ style: Style) {
            while !input.isEmpty {
                let start = input
                let position = output.length
                do { try atom(style) }
                catch {
                    // Keep an incomplete expression legible even on a truncated abstract.
                    output.deleteCharacters(in: NSRange(location: position, length: output.length - position))
                    write(String(start), style)
                    return
                }
            }
        }

        mutating func group(_ style: Style, until end: String) throws {
            while !input.isEmpty {
                if input.hasPrefix(end) { input.removeFirst(end.count); return }
                try atom(style)
            }
            throw Invalid.markup
        }

        mutating func argument(_ style: Style) throws {
            while input.first?.isWhitespace == true { input.removeFirst() }
            guard input.first != "}", input.first != "$" else { throw Invalid.markup }
            try atom(style, single: true)
        }

        mutating func atom(_ style: Style, single: Bool = false) throws {
            guard depth < 32, let ch = input.popFirst() else { throw Invalid.markup }
            depth += 1
            defer { depth -= 1 }
            var next = style
            switch ch {
            case "{":
                try group(style, until: "}")
            case "$":
                let double = input.first == "$"
                if double { input.removeFirst() }
                next.math = true
                try group(next, until: double ? "$$" : "$")
            case "\\":
                guard let first = input.popFirst() else { throw Invalid.markup }
                if first == "(" || first == "[" {
                    next.math = true
                    try group(next, until: first == "(" ? "\\)" : "\\]")
                    return
                }
                var name = String(first)
                if first.isLetter {
                    while let c = input.first, c.isLetter && c.isASCII { name.append(input.removeFirst()) }
                }
                try command(name, style)
            case "^" where style.math, "_" where style.math:
                try argument(style.script(up: ch == "^"))
            case "-" where style.math:
                write("−", style)
            case "~" where style.math:
                write(" ", style)
            default:
                var run = String(ch)
                if !single {
                    let stop = style.math ? "{}$\\^_-~" : "{}$\\"
                    while let c = input.first, !stop.contains(c), !style.math || c.isLetter == ch.isLetter {
                        run.append(input.removeFirst())
                    }
                }
                if let alphabet = style.alphabet {
                    run = String(run.map { alphabet[$0] ?? $0 })
                } else if style.math && !style.upright && ch.isLetter {
                    next.font = NSFontManager.shared.convert(style.font, toHaveTrait: .italicFontMask)
                }
                write(run, next)
            }
        }

        mutating func command(_ name: String, _ style: Style) throws {
            if let replacement = symbols[name] {
                write(replacement, style)
                return
            }
            var next = style
            next.upright = true
            switch name {
            case "mathrm", "operatorname", "mathsf":
                try argument(next)
            case "textrm", "text", "mbox":
                next.math = false
                try argument(next)
            case "mathbb", "mathcal", "mathscr":
                next.alphabet = name == "mathbb" ? doubleStruck : script
                try argument(next)
            case "ensuremath":
                next.upright = false
                next.math = true
                try argument(next)
            case "mathbf", "textbf", "boldsymbol", "emph", "mathit", "textit":
                let bold = ["mathbf", "textbf", "boldsymbol"].contains(name)
                next.font = NSFontManager.shared.convert(style.font, toHaveTrait: bold ? .boldFontMask : .italicFontMask)
                try argument(next)
            case "frac", "tfrac", "dfrac":
                try argument(style.script(up: true))
                write("⁄", style)
                try argument(style.script(up: false))
            case "sqrt":
                write("√(", style)
                try argument(style)
                write(")", style)
            case "hat", "tilde", "bar", "vec", "dot":
                try argument(style)
                let accents = ["hat":"\u{302}", "tilde":"\u{303}", "bar":"\u{304}", "vec":"\u{20D7}", "dot":"\u{307}"]
                write(accents[name]!, style)
            default:
                // Keep unknown commands together with their original arguments.
                var literal = "\\" + name
                while input.first == "{" {
                    var nesting = 0
                    repeat {
                        guard let c = input.popFirst() else { throw Invalid.markup }
                        literal.append(c)
                        if c == "{" { nesting += 1 }
                        if c == "}" { nesting -= 1 }
                    } while nesting > 0
                }
                write(literal, style)
            }
        }
    }
}
