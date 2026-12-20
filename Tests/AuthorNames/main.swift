import Foundation

func check(_ actual: String, _ expected: String) {
    precondition(actual == expected, "Expected \(expected), got \(actual)")
}

let names: [(String, String, String, String)] = [
    ("Andy Lucas", "A. Lucas", "Andy Lucas", "Lucas, Andy"),
    ("Lucas, Andy", "A. Lucas", "Andy Lucas", "Lucas, Andy"),
    ("Smith, V.", "V. Smith", "V. Smith", "Smith, V."),
    ("J.-P.~de~Gennes", "J.-P. de Gennes", "J.-P. de Gennes", "de Gennes, J.-P."),
    ("Matthew P. A. Fisher", "M. P. A. Fisher", "Matthew P. A. Fisher", "Fisher, Matthew P. A."),
    ("Fisher, Matthew P.A.", "M. P. A. Fisher", "Matthew P.A. Fisher", "Fisher, Matthew P.A."),
    ("MPA Fisher", "M. P. A. Fisher", "MPA Fisher", "Fisher, MPA"),
    ("Yi-Ming Ding", "Y.-M. Ding", "Yi-Ming Ding", "Ding, Yi-Ming"),
    ("Ding, Y.-M.", "Y.-M. Ding", "Y.-M. Ding", "Ding, Y.-M."),
    ("John von Neumann", "J. von Neumann", "John von Neumann", "von Neumann, John"),
    ("Van der Waals, Johannes Diderik", "J. D. Van der Waals", "Johannes Diderik Van der Waals", "Van der Waals, Johannes Diderik"),
    ("Gabriel {García Márquez}", "G. García Márquez", "Gabriel García Márquez", "{García Márquez}, Gabriel"),
    ("Mary Jane Smith-Jones", "M. J. Smith-Jones", "Mary Jane Smith-Jones", "Smith-Jones, Mary Jane"),
    ("Martin Luther King, Jr.", "M. L. King Jr.", "Martin Luther King Jr.", "King, Jr., Martin Luther"),
    ("King, Jr., Martin Luther", "M. L. King Jr.", "Martin Luther King Jr.", "King, Jr., Martin Luther"),
    ("John Smith III", "J. Smith III", "John Smith III", "Smith, III, John"),
    ("{Physics and Engineering}", "Physics and Engineering", "Physics and Engineering", "{Physics and Engineering}"),
    ("ATLAS Collaboration", "ATLAS Collaboration", "ATLAS Collaboration", "{ATLAS Collaboration}"),
    (#"M{\"u}ller, {\'E}ric"#, "É. Müller", "Éric Müller", #"M{\"u}ller, {\'E}ric"#),
    ("Fermi", "Fermi", "Fermi", "Fermi"),
    ("  ", "", "", "")
]
for (raw, short, full, bib) in names {
    check(AuthorNames.short(raw), short)
    check(AuthorNames.full(raw), full)
    check(AuthorNames.bib(raw), bib)
    check(AuthorNames.bib(bib), bib)
}
let authors = ["Ding, Yi-Ming", "Guo, Yuxuan", "Zhen Bi", "Yan, Zheng"]
check(AuthorNames.surname(authors[0]), "Ding")
check(AuthorNames.byline([], limit: 4), "")
check(AuthorNames.byline(["Lucas, Andy"], limit: 2), "Andy Lucas")
check(AuthorNames.byline(Array(authors.prefix(2)), limit: 2), "Yi-Ming Ding and Yuxuan Guo")
check(AuthorNames.byline(authors, limit: 4), "Yi-Ming Ding, Yuxuan Guo, Zhen Bi, and Zheng Yan")
check(AuthorNames.byline(authors, limit: 2), "Yi-Ming Ding, Yuxuan Guo et al.")
check(AuthorNames.byline(["Lucas, Andy", "others"], limit: 4), "Andy Lucas et al.")
print("Author name tests passed")
