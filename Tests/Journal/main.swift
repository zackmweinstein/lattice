import Foundation

let cases = [
    "Physical Review Letters": "Phys. Rev. Lett.",
    "Phys Rev Lett": "Phys. Rev. Lett.",
    "{Phys. Rev. B}": "Phys. Rev. B",
    "PHYSICAL REVIEW RESEARCH": "Phys. Rev. Res.",
    "PhysRevResearch": "Phys. Rev. Res.",
    "PhysRevMaterials": "Phys. Rev. Mater.",
    "Physical Review Applied": "Phys. Rev. Appl.",
    "Physical Review Materials": "Phys. Rev. Mater.",
    "Physical Review Fluids": "Phys. Rev. Fluids",
    "Physical Review Accelerators and Beams": "Phys. Rev. Accel. Beams",
    "Physical Review Physics Education Research": "Phys. Rev. Phys. Educ. Res.",
    "PRX Quantum": "PRX Quantum",
    "Reviews of Modern Physics": "Rev. Mod. Phys.",
    "RevModPhys": "Rev. Mod. Phys.",
    "  Physical Review B – Condensed Matter and Materials Physics  ": "Phys. Rev. B",
    #"Phys.~Rev.~{B}"#: "Phys. Rev. B",
    #"{\prl}"#: "Phys. Rev. Lett.",
    "Annual Review of Condensed Matter Physics": "Annu. Rev. Condens. Matter Phys.",
    "Journal of Physics: Condensed Matter": "J. Phys. Condens. Matter",
    "Journal of Statistical Mechanics: Theory and Experiment": "J. Stat. Mech.: Theory Exp.",
    "Journal of the Physical Society of Japan": "J. Phys. Soc. Jpn.",
    "The European Physical Journal B": "Eur. Phys. J. B",
    "Physical Chemistry Chemical Physics": "Phys. Chem. Chem. Phys.",
    "New Journal of Physics": "New J. Phys.",
    "Nature Physics": "Nat. Phys.",
    "Nature Communications": "Nat. Commun.",
    "Nature Reviews Materials": "Nat. Rev. Mater.",
    "Nature   Nanotechnology": "Nat. Nanotechnol.",
    "Science Advances": "Sci. Adv.",
    "Scientific Reports": "Sci. Rep.",
    "SciPost Physics Core": "SciPost Phys. Core",
    "npj Quantum Information": "npj Quantum Inf.",
    "Communications in Mathematical Physics": "Commun. Math. Phys.",
    "Proceedings of the National Academy of Sciences of the United States of America": "Proc. Natl. Acad. Sci. U.S.A.",
    #"Journal of Magnetism \& Magnetic Materials"#: "J. Magn. Magn. Mater."
]
for (source, expected) in cases {
    let actual = Journal.abbreviate(source)
    precondition(actual == expected, "Abbreviation of \(source) was \(actual), expected \(expected)")
    precondition(Journal.abbreviate(actual) == actual, "Unstable abbreviation \(actual)")
}
for series in ["A", "B", "C", "D", "E", "X"] {
    for prefix in ["Physical Review ", "PhysRev", "PR"] {
        precondition(Journal.abbreviate(prefix + series) == "Phys. Rev. " + series)
    }
}
for original in ["", "arXiv:2603.24342", "arXiv preprint arXiv:1234.56789", "CoRR", "Nature",
                 "Science", "Quantum", "Nature Unknown", "Journal of an Unknown Field",
                 "PLOS ONE", #"\myjournal"#, "Physical Review Blobs", "J. Unrecogn. Field"] {
    precondition(Journal.abbreviate(original) == original, "Unexpected change to \(original)")
}
print("Journal abbreviation tests passed")
