import Foundation

let examples = [
    ("A normal title", "A normal title"),
    ("Spin {Hall} effect in {GaAs}", "Spin Hall effect in GaAs"),
    ("{S}trong-to-{W}eak {SU(2)} symmetry", "Strong-to-Weak SU(2) symmetry"),
    ("{{Topological {QFT}}} in {2D}", "Topological QFT in 2D"),
    ("{Énergie} and {Ångström} in {α-RuCl₃}", "Énergie and Ångström in α-RuCl₃"),
    (#"{XXZ} and $H_{ij}^{(2)}$"#, #"XXZ and $H_{ij}^{(2)}$"#),
    (#"{Ising} and {$\mathbb{Z}_2$} in {2D}"#, #"Ising and $\mathbb{Z}_2$ in 2D"#),
    (#"{Hall} $$\frac{a}{b} + {C}$$ {Effect}"#, #"Hall $$\frac{a}{b} + {C}$$ Effect"#),
    (#"\(K_{ab}\) and \[U_{x}^{2}\] in {Cu}"#, #"\(K_{ab}\) and \[U_{x}^{2}\] in Cu"#),
    (#"\ensuremath{E_{F}} in a {2D} system"#, #"\ensuremath{E_{F}} in a 2D system"#),
    (#"\frac{1}{2} and \sqrt[3]{x} in {QED}"#, #"\frac{1}{2} and \sqrt[3]{x} in QED"#),
    (#"\textit{A} {QED} result"#, #"\textit{A} QED result"#),
    (#"\frac {1} {2} on a {BCS} site"#, #"\frac {1} {2} on a BCS site"#),
    ("Sets {x,y,z}, {1, 2, 3}, {} and {Ising} phases", "Sets {x,y,z}, {1, 2, 3}, {} and Ising phases"),
    (#"{DNA} and \textbf{DNA} in \custom* {a{B}}{c}"#, #"DNA and \textbf{DNA} in \custom* {a{B}}{c}"#),
    (#"{H}_{2}{O} and {Fe}^{3+}"#, #"H_{2}O and Fe^{3+}"#),
    (#"{M{\"u}ller} and {Schr{\"o}dinger}"#, #"M{\"u}ller and Schr{\"o}dinger"#),
    (#"The set \{x, y\} in {2D}"#, #"The set \{x, y\} in 2D"#),
    (#"\$1 \& {More}"#, #"\$1 \& More"#),
    ("Unclosed {group", "Unclosed {group"),
    ("{Word} and }", "{Word} and }"),
    (#"Partial $x_{a} and {B}"#, #"Partial $x_{a} and {B}"#),
    (#"{A} plus \broken{thing"#, #"{A} plus \broken{thing"#)
]
for (source, expected) in examples {
    let display = TitleText.display(source)
    precondition(display == expected, "Expected '\(expected)', got '\(display)'")
}
let deep = String(repeating: "{", count: 10_000) + "Title" + String(repeating: "}", count: 10_000)
precondition(TitleText.display(deep) == "Title")
print("Title display tests passed")
