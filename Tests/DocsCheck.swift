import Foundation

/// Keeps the documents pointing at things that exist: every relative link and picture in the READMEs,
/// AGENTS.md and docs leads to a file, and every `#anchor` to a heading in it.
@main
enum DocsCheck {
    static func main() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        var pages = ["README.md", "README.zh-TW.md", "AGENTS.md"].map { root.appendingPathComponent($0) }
        let docs = FileManager.default.enumerator(at: root.appendingPathComponent("docs"), includingPropertiesForKeys: nil)
        while let file = docs?.nextObject() as? URL { if file.pathExtension == "md" { pages.append(file) } }
        precondition(pages.count > 3, "No documents found; run from the repository root")

        var failures: [String] = [], checked = 0
        for page in pages {
            let name = page.path.replacingOccurrences(of: root.path + "/", with: "")
            for (number, line) in try prose(of: page) {
                for link in links(in: line) where !link.contains(":") && !link.hasPrefix("//") {
                    checked += 1
                    let parts = link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                    let path = parts[0].removingPercentEncoding ?? parts[0]
                    let target = path.isEmpty ? page : page.deletingLastPathComponent().appendingPathComponent(path).standardizedFileURL
                    guard FileManager.default.fileExists(atPath: target.path) else {
                        failures.append("\(name):\(number): \(link) does not exist; point it at the file's new place or remove the link")
                        continue
                    }
                    guard parts.count == 2, target.pathExtension == "md" else { continue }
                    let anchor = parts[1].removingPercentEncoding ?? parts[1]
                    if try !anchors(of: target).contains(anchor) {
                        failures.append("\(name):\(number): \(link) names no heading in \(target.lastPathComponent); use the heading's current words")
                    }
                }
            }
        }

        if failures.isEmpty {
            precondition(checked > 0, "No links found")
            print("Docs checks passed: \(checked) links in \(pages.count) documents")
        } else {
            failures.forEach { print("FAIL \($0)") }
            exit(1)
        }
    }

    /// The numbered lines outside fenced code.
    private static func prose(of page: URL) throws -> [(Int, String)] {
        var fenced = false
        return try String(contentsOf: page, encoding: .utf8).components(separatedBy: "\n").enumerated().compactMap { index, line in
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { fenced.toggle(); return nil }
            return fenced ? nil : (index + 1, line)
        }
    }

    private static func links(in line: String) -> [String] {
        line.matches(of: #/\]\(([^)\s]+)\)/#).map { String($0.1) }
            + line.matches(of: #/(?:src|href)="([^"]+)"/#).map { String($0.1) }
    }

    /// The anchors GitHub gives a page's headings: lower case, no punctuation, hyphens for spaces, and a
    /// number after a repeated one.
    private static func anchors(of page: URL) throws -> Set<String> {
        var seen: [String: Int] = [:], found: Set<String> = []
        for (_, line) in try prose(of: page) {
            guard let heading = line.firstMatch(of: #/^#{1,6} +(.+?)\s*$/#) else { continue }
            let text = String(heading.1).replacing(#/\[([^\]]*)\]\([^)]*\)/#) { $0.1 }
            let kept = text.lowercased().unicodeScalars.filter {
                CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" || $0 == "_"
            }
            let slug = String(String.UnicodeScalarView(kept)).replacingOccurrences(of: " ", with: "-")
            let count = seen[slug, default: 0]
            seen[slug] = count + 1
            found.insert(count == 0 ? slug : "\(slug)-\(count)")
        }
        return found
    }
}
