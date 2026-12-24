import Foundation

/// What a file change would do, line by line, for the approval card. Each line starts with "-", "+"
/// or a space, as in a patch; "@" starts a line that names a file or stands for lines left out.
enum RequestDiff {
    /// Unchanged lines kept around a change.
    static let context = 2
    /// Past this many changed lines comparing costs more than it tells, so the old goes and the new comes whole.
    static let compareLimit = 1500
    /// More lines than anyone reads on a card; the request stays in the agent.
    static let lineLimit = 600
    static let fileLimit = 200_000

    /// The change a tool call asks for, or nil when the call changes no file or does not say how.
    /// `current` reads the file a whole-file write would replace.
    static func text(tool: String, input: [String: Any], shortPath: (String) -> String,
                     current: (String) -> Current = read) -> String? {
        var lines: [String]
        switch tool {
        case "Edit":
            guard let old = input["old_string"] as? String, let new = input["new_string"] as? String else { return nil }
            lines = compare(old, new)
        case "MultiEdit":
            guard let edits = input["edits"] as? [[String: Any]], !edits.isEmpty else { return nil }
            lines = []
            for (index, edit) in edits.enumerated() {
                guard let old = edit["old_string"] as? String, let new = edit["new_string"] as? String else { return nil }
                let everywhere = edit["replace_all"] as? Bool == true ? " · replace_all: true" : ""
                lines.append("@ \(index + 1)/\(edits.count)" + everywhere)
                lines += compare(old, new)
            }
        case "Write":
            guard let new = input["content"] as? String, let path = input["file_path"] as? String else { return nil }
            switch current(path) {
            case .missing, .text(""): lines = fileLines(new).map { "+" + $0 }
            case .text(let old): lines = new.isEmpty ? fileLines(old).map { "-" + $0 } : compare(old, new)
            // What would be lost cannot be shown, so say that something is.
            case .unreadable: lines = ["@ overwrite: true"] + split(new).map { "+" + $0 }
            }
        case "NotebookEdit":
            guard let new = input["new_source"] as? String else { return nil }
            // The call has only the new text. Without a mode it replaces the cell, which must not look like an addition.
            let mode = input["edit_mode"] as? String ?? "replace"
            let cell = [(input["cell_id"] as? String).map { "cell_id: " + $0 }, "edit_mode: " + mode,
                        mode == "replace" ? "overwrite: true" : nil].compactMap { $0 }
            lines = ["@ " + cell.joined(separator: " · ")] + (new.isEmpty ? [] : split(new).map { "+" + $0 })
        case "apply_patch":
            guard let patch = input["command"] as? String ?? input["patch"] as? String,
                  patch.contains("*** Begin Patch") else { return nil }
            lines = self.patch(patch, shortPath: shortPath)
        default:
            return nil
        }
        // A carriage return would break the line on the card and hide what follows it.
        return lines.isEmpty ? nil : lines.map { $0.replacingOccurrences(of: "\r", with: "␍") }.joined(separator: "\n")
    }

    static func split(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    /// A whole file's lines; the newline that ends the last one starts no other.
    private static func fileLines(_ text: String) -> [String] {
        let lines = split(text)
        return lines.last == "" ? lines.dropLast() : lines
    }

    /// Lines added and removed, for the short form of a request.
    static func counts(_ diff: String) -> (added: Int, removed: Int) {
        let lines = split(diff)
        return (lines.count { $0.hasPrefix("+") }, lines.count { $0.hasPrefix("-") })
    }

    // MARK: Files

    enum Current: Equatable { case missing, text(String), unreadable }

    /// Runs in the hook, as the same user the agent writes as.
    static func read(_ path: String) -> Current {
        var info = stat()
        guard stat(path, &info) == 0 else { return errno == ENOENT ? .missing : .unreadable }
        // Opening a pipe or a device could wait forever.
        guard info.st_mode & S_IFMT == S_IFREG, info.st_size <= fileLimit,
              let data = FileManager.default.contents(atPath: path),
              let text = String(data: data, encoding: .utf8) else { return .unreadable }
        return .text(text)
    }

    // MARK: Comparing

    /// Equal only when written with the same bytes. Swift also calls "é" equal to "e" and an accent.
    private struct Line: Equatable {
        let text: String
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.text.utf8.elementsEqual(rhs.text.utf8) }
    }

    static func compare(_ old: String, _ new: String) -> [String] {
        let before = old.isEmpty ? [] : split(old).map(Line.init), after = new.isEmpty ? [] : split(new).map(Line.init)
        var start = 0
        while start < min(before.count, after.count), before[start] == after[start] { start += 1 }
        var end = 0
        while end < min(before.count, after.count) - start, before[before.count - 1 - end] == after[after.count - 1 - end] { end += 1 }
        let removed = Array(before[start..<before.count - end]), added = Array(after[start..<after.count - end])
        guard !removed.isEmpty || !added.isEmpty else { return [] }

        var middle: [String] = []
        if removed.count + added.count > compareLimit {
            middle = removed.map { "-" + $0.text } + added.map { "+" + $0.text }
        } else {
            var gone = Set<Int>(), came = Set<Int>()
            for change in added.difference(from: removed) {
                switch change {
                case .remove(let offset, _, _): gone.insert(offset)
                case .insert(let offset, _, _): came.insert(offset)
                }
            }
            var left = 0, right = 0
            while left < removed.count || right < added.count {
                if left < removed.count, gone.contains(left) {
                    middle.append("-" + removed[left].text); left += 1
                } else if right < added.count, came.contains(right) {
                    middle.append("+" + added[right].text); right += 1
                } else {
                    middle.append(" " + removed[left].text); left += 1; right += 1
                }
            }
        }
        return folded(before[..<start].map { " " + $0.text } + middle + before[(before.count - end)...].map { " " + $0.text })
    }

    /// Leaves out unchanged lines far from any change.
    private static func folded(_ lines: [String]) -> [String] {
        var kept = [Bool](repeating: false, count: lines.count)
        for (index, line) in lines.enumerated() where !line.hasPrefix(" ") {
            for near in max(0, index - context)...min(lines.count - 1, index + context) { kept[near] = true }
        }
        var result: [String] = []
        for (index, line) in lines.enumerated() {
            if kept[index] { result.append(line) } else if index == 0 || kept[index - 1] { result.append("@ …") }
        }
        return result
    }

    /// A Codex patch already is one; only its frame goes, and its paths are shortened.
    private static func patch(_ patch: String, shortPath: (String) -> String) -> [String] {
        split(patch).compactMap { line in
            if line.hasPrefix("*** Begin Patch") || line.hasPrefix("*** End Patch") || line.hasPrefix("*** End of File") { return nil }
            if line.hasPrefix("*** ") {
                let header = line.dropFirst(4)
                guard let colon = header.range(of: ": ") else { return "@ " + header }
                return "@ " + header[..<colon.upperBound] + shortPath(String(header[colon.upperBound...]))
            }
            if line.isEmpty { return nil }
            return ["+", "-", " ", "@"].contains(line.first) ? line : "@ " + line
        }
    }
}
