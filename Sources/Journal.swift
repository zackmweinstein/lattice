import Foundation

// A local, physics-focused subset of ISO 4. Use the ISSN title-word rules
// (https://www.issn.org/services/online-services/access-to-the-ltwa/) and
// preserve an unfamiliar title intact rather than guessing its abbreviation.
enum Journal {
    private static let words: [String: String] = {
        // Index the full words and their abbreviated forms. This also restores
        // punctuation in metadata such as "Phys Rev Lett".
        let groups = [
            "Acad. academy", "Accel. accelerators", "Adv. advanced advances",
            "Am. american", "Ann. annals", "Annu. annual", "Appl. applied applications",
            "Chem. chemical chemistry", "Commun. communications communication",
            "Comput. computational computation computing computer", "Condens. condensed",
            "Conf. conference", "Contemp. contemporary", "Educ. education",
            "Electron. electronics electronic", "Eng. engineering", "Eur. european",
            "Europhys. europhysics", "Exp. experiment experimental", "Funct. functional",
            "Gen. general", "Inf. information", "Inst. institute", "Instrum. instruments instrumentation",
            "Int. international", "J. journal", "Jpn. japan japanese", "Lett. letters",
            "Magn. magnetic magnetism", "Mater. material materials", "Math. mathematics mathematical",
            "Mech. mechanics", "Mod. modern", "Mol. molecular", "Nanotechnol. nanotechnology",
            "Nat. nature", "Natl. national", "Nucl. nuclear", "Opt. optics optical",
            "Photonics", "Phys. physics physical", "Proc. proceedings", "Process. processing",
            "Prog. progress", "Rep. reports", "Res. research", "Rev. review reviews",
            "Sci. science sciences scientific", "Ser. series", "Soc. society", "Spec. special",
            "Stat. statistical statistics", "Syst. systems", "Technol. technology",
            "Temp. temperature", "Theor. theoretical", "Top. topics", "Trans. transactions",
            "ACS", "APS", "Beams", "Biosystems", "Core", "Energy", "Fluids", "High",
            "IEEE", "Life", "Low", "Matter", "Nano", "New", "npj", "Open", "PRX", "Quantum",
            "SciPost", "Soft", "Solid", "Solids", "State", "Theory", "Today"
        ]
        var result: [String: String] = [:]
        for group in groups {
            let forms = group.split(separator: " ")
            let abbreviation = String(forms[0])
            for form in forms {
                result[form.lowercased().filter { $0 != "." }] = abbreviation
            }
        }
        return result
    }()

    // Common BibTeX, publisher, and arXiv aliases, plus series and subtitles.
    private static let aliases: [String: String] = {
        var result = [
            "prl": "Phys. Rev. Lett.", "physrevlett": "Phys. Rev. Lett.",
            "rmp": "Rev. Mod. Phys.", "revmodphys": "Rev. Mod. Phys.",
            "prr": "Phys. Rev. Res.", "prab": "Phys. Rev. Accel. Beams",
            "physrevaccelbeams": "Phys. Rev. Accel. Beams",
            "physrevphyseducres": "Phys. Rev. Phys. Educ. Res.",
            "physicalreviewxquantum": "PRX Quantum", "physicalreviewxlife": "PRX Life",
            "physicalreviewxenergy": "PRX Energy", "jhep": "J. High Energy Phys.",
            "pnas": "Proc. Natl. Acad. Sci. U.S.A.",
            "proceedingsofthenationalacademyofsciencesoftheunitedstatesofamerica": "Proc. Natl. Acad. Sci. U.S.A.",
            "proceedingsofthenationalacademyofsciencesusa": "Proc. Natl. Acad. Sci. U.S.A.",
            "procnatlacadsciusa": "Proc. Natl. Acad. Sci. U.S.A.",
            "journalofstatisticalmechanicstheoryandexperiment": "J. Stat. Mech.: Theory Exp.",
            "jstatmechtheoryexp": "J. Stat. Mech.: Theory Exp.",
            "journalofphysicsamathematicalandtheoretical": "J. Phys. A Math. Theor.",
            "journalofphysicsamathematicalandgeneral": "J. Phys. A Math. Gen.",
            "physicaastatisticalmechanicsanditsapplications": "Physica A",
            "physicacsuperconductivityanditsapplications": "Physica C",
            "epleurophysicsletters": "EPL", "europhysicslettersepl": "EPL"
        ]
        for series in ["A", "B", "C", "D", "E", "X", "Applied", "Research", "Materials", "Fluids", "Letters"] {
            for prefix in ["pr", "physrev", "physicalreview"] {
                let short = words[series.lowercased()] ?? series
                result[prefix + series.lowercased()] = "Phys. Rev. " + short
            }
        }
        return result
    }()

    private static let skip: Set<String> = ["the", "of", "for", "on", "and", "in", "to", "an"]

    static func abbreviate(_ name: String) -> String {
        let original = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty, !original.lowercased().hasPrefix("arxiv") else { return original }
        let parts = original.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !parts.isEmpty else { return original }
        if let alias = aliases[parts.joined()] { return alias }

        // Older APS records can append a descriptive subtitle after a series letter.
        if parts.count > 3, ["physical", "phys"].contains(parts[0]), ["review", "rev"].contains(parts[1]),
           ["a", "b", "c", "d", "e"].contains(parts[2]) {
            return "Phys. Rev. " + parts[2].uppercased()
        }
        // Standalone journal names such as Nature, Science and Quantum stay whole.
        guard parts.count > 1 else { return original }
        var result: [String] = []
        for word in parts where !skip.contains(word) {
            if let short = words[word] { result.append(short) }
            else if word.count == 1, word.first?.isLetter == true { result.append(word.uppercased()) }
            else { return original }
        }
        return result.count > 1 ? result.joined(separator: " ") : original
    }
}
