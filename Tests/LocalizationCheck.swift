import Foundation

/// Keeps every translation complete: each piece of interface text in the sources has an entry in
/// every language, no entry is left behind after its text is removed, and format strings keep
/// their placeholders.
@main
enum LocalizationCheck {
    static func main() throws {
        let translated = SettingsLanguage.allCases.filter { $0 != .traditionalChinese }
        var failures: [String] = []

        let used = try interfaceText()
        precondition(!used.isEmpty, "No interface text found; run from the repository root")
        for language in translated {
            let table = language.table
            precondition(!table.isEmpty, "\(language.rawValue).lproj did not load")
            for key in used.sorted() where table[key] == nil {
                failures.append("\(language.rawValue): missing translation for \"\(key)\"")
            }
            for key in Set(table.keys).subtracting(used).sorted() {
                failures.append("\(language.rawValue): \"\(key)\" is no longer used")
            }
            for (key, value) in table where placeholders(in: key) != placeholders(in: value) {
                failures.append("\(language.rawValue): \"\(value)\" must keep the placeholders, in order, of \"\(key)\"")
            }
        }

        // The tables have one form for every number, so a count before a plural would read "1 turns".
        // Files are counted only from two on.
        for (key, value) in SettingsLanguage.english.table where key != "%d 個檔案" && value.range(of: "%d [a-z ]*s\\b", options: .regularExpression) != nil {
            failures.append("en: \"\(value)\" reads wrong for 1")
        }

        if failures.isEmpty {
            precondition(SettingsLanguage.english.format("上次更新 %@", "now") == "Updated now")
            precondition(SettingsLanguage.japanese.format("新增%@", "CPU") == "CPUを追加")
            precondition(SettingsLanguage.traditionalChinese.format("%@ 點", "30") == "30 點")
            precondition(SettingsLanguage.japanese.text("尚未翻譯的文字") == "尚未翻譯的文字")
            print("Localization checks passed: \(used.count) strings in \(translated.count) languages")
        } else {
            failures.forEach { print("FAIL \($0)") }
            exit(1)
        }
    }

    /// Traditional Chinese string literals in the app sources and bundled pets. Lines marked
    /// `i18n-ignore` hold data such as lyric credits rather than interface text.
    private static func interfaceText() throws -> Set<String> {
        let chinese = try NSRegularExpression(pattern: "[\\u3040-\\u30ff\\u4e00-\\u9fff]")
        let literal = try NSRegularExpression(pattern: #""((?:[^"\\]|\\.)*)""#)
        var found: Set<String> = []
        let sources = URL(fileURLWithPath: "Sources/Boughmate")
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            where file.pathExtension == "swift" && file.lastPathComponent != "SettingsLanguage.swift" {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                let line = String(line)
                if line.contains("i18n-ignore") || line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                for match in literal.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    guard let range = Range(match.range(at: 1), in: line) else { continue }
                    let text = String(line[range])
                    if chinese.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
                        found.insert(text)
                    }
                }
            }
        }
        let pets = URL(fileURLWithPath: "Resources/Pets")
        for file in try FileManager.default.contentsOfDirectory(at: pets, includingPropertiesForKeys: nil)
            where file.pathExtension == "json" {
            let pet = try JSONDecoder().decode(NotchPetDefinition.self, from: Data(contentsOf: file))
            found.insert(pet.name)
            for pose in pet.poses { found.insert(pet.label(for: pose)) }
        }
        return found
    }

    /// The arguments a format string takes, in argument order: `%@` and `%d` by where they stand,
    /// `%2$@` by its number. Swapping `%@` and `%d` would read an argument as the wrong type.
    private static func placeholders(in text: String) -> [String] {
        var next = 0
        return text.matches(of: #/%(?:(\d+)\$)?([@d])/#).map { match in
            next += 1
            return (match.1.flatMap { Int($0) } ?? next, String(match.2))
        }
        .sorted { $0.0 < $1.0 }
        .map { "\($0.0)\($0.1)" }
    }
}
