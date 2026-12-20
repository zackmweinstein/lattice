import Foundation

let zotero = #"""
% @article{ignored, title={Ignore this}}
@Comment{library @book{also-ignored, title={Ignored}}}
@PREAMBLE{"\newcommand{\test}{hi}"}
@string{pr = "Physical Review "}
@article{garcia2024,
    title = {{Spin-$\frac{1}{2}$ phases in {ABC} and {DEF}}},
    author = {García, E. and A. Liu and {Theory and Experiment Collaboration}},
    journal = PR # "Letters", year = 2024,
    volume = {132}, number = {5}, pages = {123–130},
    doi = {10.1103/Example.132.123},
    file = {local.pdf}, note = {Try the {XXZ} limit},
    url = {https://example.org/paper_v1?src=x&y=2},
    abstract = {Magnetic phases in solids, as a function of $J_z$.},
    eprint = {2312.00001}, archivePrefix = {arXiv},
    primaryClass = {cond-mat.str-el},
}
@inproceedings(other:Key,
    title = "An {Example} of {\"o} and an {inner {group}}",
    author = "D. Ng
         AND  Chen, Xi",
    date = {2010-04-01}, booktitle = {Proceedings of {X}}
)
"""#

let parsed = try BibTeX.parse(zotero)
precondition(parsed.count == 2)
var first = parsed[0], second = parsed[1]
first.id = 1
second.id = 2
precondition(first.title == #"Spin-$\frac{1}{2}$ phases in {ABC} and {DEF}"#)
precondition(first.journal == "Physical Review Letters")
precondition(first.authors == ["García, E.", "A. Liu", "{Theory and Experiment Collaboration}"])
precondition(first.arxiv == "2312.00001" && first.extra == ["primaryclass": "cond-mat.str-el"])
precondition(first.notes == "Try the {XXZ} limit")
precondition(second.year == "2010" && second.type == "inproceedings")
precondition(second.month == "4" && second.dateLabel == "Apr 2010")
let dates = try BibTeX.parse("""
@article{a, title={Test}, author={S. Li}, year=2026, month=jan}
@article{b, title={Test}, author={S. Li}, date={2025-02}, month={Sept.}}
@article{c, title={Test}, author={S. Li}, date={2025-02-14}, year=2026}
@article{d, title={Test}, author={S. Li}, year=2025, month={12}}
@article{e, title={Test}, author={S. Li}, year=2025, month={13}}
@article{f, title={Test}, author={S. Li}, date={2025-06}}
""")
precondition(dates.map(\.dateLabel) == ["Jan 2026", "Sep 2025", "2026", "Dec 2025", "2025", "Jun 2025"])
precondition(Paper(year: "2026", arxiv: "2603.24342").dateLabel == "Mar 2026")
precondition(Paper(arxiv: "cond-mat/9912345").dateLabel == "Dec 1999")
precondition(Paper(year: "2026", arxiv: "2511.10000").dateLabel == "2026")
precondition(Paper(journal: "Phys. Rev. B", year: "2026", arxiv: "2603.24342").dateLabel == "2026")
precondition(second.authors == ["D. Ng", "Chen, Xi"])
precondition(second.extra["booktitle"] == "Proceedings of {X}")
var options = BibOptions()
let keys = BibTeX.keys(for: [first, second], options: options)
precondition(keys == [1: "garcia2024", 2: "other:Key"])
let bib = BibTeX.render(first, key: keys[1]!, options: options)
precondition(bib.contains(#"title = {{Spin-$\frac{1}{2}$ phases in {ABC} and {DEF}}}"#))
precondition(bib.contains("pages = {123--130}"))
precondition(bib.contains("archiveprefix = {arXiv}"))
precondition(bib.contains("eprint = {2312.00001}"))
precondition(!bib.contains("abstract =") && !bib.contains("file =") && !bib.contains("note ="))
let roundtrip = try BibTeX.parse(bib)
precondition(roundtrip[0].title == first.title && roundtrip[0].authors == first.authors)

options.fields = ["year", "title", "url"]
let minimal = BibTeX.render(first, key: "K", options: options)
precondition(minimal == """
@article{K,
  title = {{\(first.title)}},
  year = {2024},
  url = {\(first.url)},
}
""")
options.useOriginalKeys = false
options.pattern = "{author}:{year}-{journal}-{title}"
let custom = BibTeX.keys(for: [first, second], options: options)
precondition(custom[1] == "Garcia:2024-PRL-Spin")
precondition(custom[2] == "Ng:2010--Example")
options.pattern = "{authors}{year}"
precondition(BibTeX.keys(for: [first, second], options: options) == [1:"GLT2024", 2:"NC2010"])
options.pattern = "{author}"
options.useOriginalKeys = true
var clones = (1...32).map { Paper(id: Int64($0), title: "Title", authors: ["A. Foo"]) }
clones[5].key = "foo"
clones[10].key = "fooa"
let collisions = BibTeX.keys(for: clones, options: options)
precondition(collisions == BibTeX.keys(for: clones.reversed(), options: options))
precondition(collisions[6] == "foo" && collisions[1] == "Foob")
precondition(collisions[28] == "Fooaa")
precondition(Set(collisions.values.map { $0.lowercased() }).count == clones.count)

var capture = Paper(id: 3, title: #"A&B at 5% doping in $x_i$ and \(\alpha_0\) at B_z"#,
                    authors: ["J. Chen"], year: "2022", arxiv: "2205.00001")
let escaped = BibTeX.render(capture, key: "C", options: BibOptions())
precondition(escaped.hasPrefix("@article{C,"))
let ding = Paper(id: 88, title: #"Strong-to-Weak Spontaneous Symmetry Breaking in a $(2+1)$D Transverse-Field Ising Model under Decoherence"#,
                 authors: ["Yi-Ming Ding", "Guo, Yuxuan", "Zhen Bi", "Zheng Yan"],
                 year: "2026", arxiv: "2603.24342", type: "misc", key: "ding_strong-to-weak_2026",
                 extra: ["primaryclass": "cond-mat"])
let preprint = BibTeX.render(ding, key: ding.key, options: BibOptions())
precondition(preprint == """
@article{ding_strong-to-weak_2026,
  title = {{Strong-to-Weak Spontaneous Symmetry Breaking in a $(2+1)$D Transverse-Field Ising Model under Decoherence}},
  author = {Ding, Yi-Ming and Guo, Yuxuan and Bi, Zhen and Yan, Zheng},
  year = {2026},
  journal = {arXiv:2603.24342},
  url = {https://arxiv.org/abs/2603.24342},
}
""")
let reloaded = try BibTeX.parse(preprint)[0]
precondition(reloaded.arxiv == "2603.24342")
precondition(BibTeX.render(reloaded, key: reloaded.key, options: BibOptions()) == preprint)
let withoutLink = BibTeX.render(ding, key: ding.key, options: BibOptions(preprintURL:false))
precondition(!withoutLink.contains("url =") && withoutLink.contains("journal = {arXiv:2603.24342}"))
let oldOptions = try JSONDecoder().decode(BibOptions.self, from: Data(#"{"fields":["title","year","journal","author"],"pattern":"{author}","useOriginalKeys":true}"#.utf8))
precondition(BibTeX.render(ding, key: ding.key, options: oldOptions) == preprint)
var published = ding
published.type = "article"
published.journal = "Phys. Rev. B"
let journalText = BibTeX.render(published, key: ding.key, options: BibOptions())
precondition(journalText.contains("journal = {Phys. Rev. B}") && !journalText.contains("journal = {arXiv:"))
precondition(escaped.contains(#"A\&B at 5\% doping in $x_i$ and \(\alpha_0\) at B\_z"#))
capture.title = "α-RuCl₃ at 10 ± 1 K with Δ ≠ 0"
let unicode = BibTeX.render(capture, key: "Unicode", options: BibOptions())
precondition(unicode.contains(#"\ensuremath{\alpha}-RuCl\ensuremath{{}_{3}}"#))
precondition(unicode.contains(#"\ensuremath{\Delta} \ensuremath{\neq} 0"#))
// Reimport the exported file and regenerate even non-pinned keys. A second
// export should match byte for byte, including escaping, braces and math.
let escapedInput = try BibTeX.parse(##"""
@article{original,
 title = {{X\&Y at 5\%: $H_i^2$ and \ensuremath{\mu_0 H^2} with \(\vec{k}_z\)}},
 author = {Smith, J. and {Physics \& Engineering Collaboration}},
 journal = {Research \& Development},
 year = 2025, pages={101--155},
 url = {https://example.org/paper_1?x=1&y=2},
 note = {Reuse \#1 with $E_0$.},
 abstract = {The $g_2$ coefficient in an $\mathrm{SU}(2)$ model.}
}
"""##)
let all = BibOptions(fields: Set(BibOptions.availableFields), useOriginalKeys: false)
for source in [first, second, capture, escapedInput[0], try BibTeX.parse(escaped)[0]] {
    let generated = BibTeX.keys(for: [source], options: all)[source.id]!
    let exported = BibTeX.render(source, key: generated, options: all)
    let reimported = try BibTeX.parse(exported)[0]
    let regenerated = BibTeX.keys(for: [reimported], options: all)[reimported.id]!
    precondition(generated == regenerated && reimported.key == generated)
    precondition(BibTeX.render(reimported, key: regenerated, options: all) == exported)
}
capture.title = "Unmatched { or {{ only"
let unbalanced = BibTeX.render(capture, key: "Test", options: BibOptions())
precondition(unbalanced.contains(#"Unmatched \textbraceleft{} or \textbraceleft{}\textbraceleft{} only"#))
var batch = BibTeX.Batch()
try batch.append(#"""
@CONTROL{REVTEX42Control}
@misc{Note1, note={See Eq.~\eqref{eq:dispersion}.}}
@book{b,authors={A}}
"""#)
precondition(batch.papers.isEmpty && batch.skipped == 3)
try batch.append(#"""
@string{firstName = "Andy"}
@misc{preprint, title = {A paper}, author = firstName # " Lucas", eprint={2601.00001}}
@MiSc(Note2, note="See a {related} calculation.")
@misc{Note3, author={Fisher, Matthew P. A.}, title={{  }}}
@article{Note4, title={No author}}
@article{Note5, title={Empty author}, author={{ }}}
@article{Note6, author={A. Author}}
@article{control, author={{Physics and Engineering Group}}, title={A result}}
@misc{Note7,}
"""#)
precondition(batch.skipped == 9)
precondition(batch.papers.map(\.key) == ["preprint", "control"])
precondition(batch.papers.first?.authors == ["Andy Lucas"])
precondition(batch.papers.last?.authors == ["{Physics and Engineering Group}"])
for bad in ["", "@misc{x,title={unfinished}", "@article{a,title=}"] {
    do {
        _ = try BibTeX.parse(bad)
        fatalError("Expected a parse error for \(bad)")
    } catch { precondition(error.localizedDescription.contains("line")) }
}

// Optional output for a smoke test with an installed TeX distribution.
if let output = CommandLine.arguments.dropFirst().first {
    try [bib, escaped, unicode, preprint].joined(separator: "\n\n").write(toFile: output, atomically: true, encoding: .utf8)
}
print("BibTeX tests passed")
