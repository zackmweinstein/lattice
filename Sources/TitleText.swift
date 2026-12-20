import Foundation

enum TitleText {
    // Plain titles from websites can have literal sets with unescaped braces.
    private static func looksLikeSet(_ input: Substring) -> Bool {
        if input.first == "}" { return true }
        let body = input.prefix { $0 != "{" && $0 != "}" }
        guard body.contains(",") else { return false }
        return body.split(separator: ",").allSatisfy { $0.trimmingCharacters(in: .whitespaces).count <= 2 }
    }

    // Hide text-level BibTeX case guards only in the UI. TeX commands and
    // formulas still need their original delimiters and argument grouping.
    static func display(_ title: String) -> String {
        guard title.contains("{") else { return title }
        var input = title[...]
        var result = ""
        result.reserveCapacity(title.utf8.count)
        var textDepth = 0
        var literalDepth = 0
        var mathEnd: String?
        enum Argument { case none, script, command, pair }
        var argument = Argument.none

        while let first = input.first {
            if let end = mathEnd, input.hasPrefix(end) {
                result += end
                input.removeFirst(end.count)
                mathEnd = nil
                continue
            }
            input.removeFirst()
            if first == "\\", let command = input.popFirst() {
                result.append(first)
                result.append(command)
                guard mathEnd == nil && literalDepth == 0 else { continue }
                if command == "(" { mathEnd = "\\)" }
                if command == "[" { mathEnd = "\\]" }
                if command.isLetter {
                    var name = String(command)
                    while input.first?.isLetter == true { name.append(input.removeFirst()) }
                    result += name.dropFirst()
                    if input.first == "*" { result.append(input.removeFirst()) }
                    argument = ["frac", "tfrac", "dfrac", "binom", "href"].contains(name) ? .pair : .command
                } else {
                    argument = "'\"`^~=.".contains(command) ? .script : .none
                }
                continue
            }
            if mathEnd != nil { result.append(first); continue }
            if literalDepth > 0 {
                if first == "{" { literalDepth += 1 }
                if first == "}" { literalDepth -= 1 }
                // Consecutive braced groups may belong to the same command.
                if literalDepth == 0 {
                    if argument == .pair { argument = .command }
                    else if input.first != "{" { argument = .none }
                }
                result.append(first)
                continue
            }
            switch first {
            case "$":
                mathEnd = input.first == "$" ? "$$" : "$"
                if input.first == "$" { result.append(input.removeFirst()) }
                argument = .none
            case "{" where argument != .none || input.first == "\\" || looksLikeSet(input):
                literalDepth = 1
                if argument == .script { argument = .none }
            case "{":
                textDepth += 1
                continue
            case "}":
                guard textDepth > 0 else { return title }
                textDepth -= 1
                argument = .none
                continue
            case "[" where argument == .command:
                guard let end = input.firstIndex(of: "]") else { return title }
                result.append(first)
                result += input[...end]
                input = input[input.index(after: end)...]
                continue
            default:
                if !first.isWhitespace { argument = first == "_" || first == "^" ? .script : .none }
            }
            result.append(first)
        }
        // Leave malformed or ambiguous input intact.
        return textDepth == 0 && literalDepth == 0 && mathEnd == nil ? result : title
    }
}
