import AppKit

let font = NSFont.systemFont(ofSize: 15, weight: .medium)
func render(_ source: String) -> NSAttributedString {
    MathText.render(source, font: font, color: .white)
}

let examples: [(String, String)] = [
    ("An ordinary title", "An ordinary title"),
    (#"Strong-to-Weak in a $(2+1)$D Ising Model"#, "Strong-to-Weak in a (2+1)D Ising Model"),
    (#"$\alpha$-RuCl$_3$ and \(\Delta \neq 0\)"#, "α-RuCl3 and Δ ≠ 0"),
    (#"\[\langle\psi|\hat{H}|\psi\rangle \geq E_0\]"#, "⟨ψ|Ĥ|ψ⟩ ≥ E0"),
    (#"$$\frac{1}{2} \times \sqrt{2}$$"#, "1⁄2 × √(2)"),
    (#"\ensuremath{\sigma_{xy}} at 5\% doping \& \$1"#, "σxy at 5% doping & $1"),
    (#"{SU(2)} and $U(1) \otimes U(1)$"#, "SU(2) and U(1) ⊗ U(1)"),
    (#"Unknown $\localmacro{a_{b}}$ is preserved"#, #"Unknown \localmacro{a_{b}} is preserved"#),
    (#"$\alpha$ in a truncated $x_{"#, #"α in a truncated $x_{"#),
    (#"$\mathbb{Z}_2$ and $\mathcal{H}$"#, "ℤ2 and ℋ"),
    (#"$\mathrm{H_2O}$"#, "H2O"),
    ("Plain_sample.txt", "Plain_sample.txt")
]
for (text, expected) in examples {
    let output = render(text).string
    precondition(output == expected, "Expected \(expected), got \(output)")
}
let runs = render(#"$T_{\mathrm{c}}^2$"#)
precondition(runs.string == "Tc2")
func offset(_ position: Int) -> CGFloat { runs.attribute(.baselineOffset, at: position, effectiveRange: nil) as! CGFloat }
precondition(offset(1) < 0 && offset(2) > 0)
precondition((runs.attribute(.font, at: 1, effectiveRange: nil) as! NSFont).pointSize < font.pointSize)
precondition((runs.attribute(.foregroundColor, at: 0, effectiveRange: nil) as! NSColor) == .white)
let malformed = String(repeating: "{", count: 10000)
precondition(render(malformed).string == malformed)
print("MathText tests passed")
