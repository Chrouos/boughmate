import Foundation

/// What a command may do that matters before allowing it, in plain words. Worked out here from the
/// command itself, not from what the agent says about it. It errs towards saying too much, and a
/// request without any is not thereby harmless.
enum RequestEffect: CaseIterable {
    case unsandboxed, admin, deletes, rewritesGit, publishes, installs, network, stopsPrograms

    var title: String {
        switch self {
        case .unsandboxed: "不受沙盒限制"
        case .admin: "使用管理員權限"
        case .deletes: "刪除檔案"
        case .rewritesGit: "捨棄或改寫 Git 內容"
        case .publishes: "發布到網路上"
        case .installs: "安裝或移除套件"
        case .network: "連線到網路"
        case .stopsPrograms: "結束其他程式"
        }
    }

    private var pattern: String {
        switch self {
        case .unsandboxed: #"^dangerouslyDisableSandbox: true$"#
        case .admin: Self.command + #"(?:sudo|doas)\b"#
        case .deletes: Self.command + #"(?:rm|rmdir|unlink|shred|trash)\s|\bfind\s.*\s-delete\b|"# + Self.git + #"clean\b"#
        case .rewritesGit: Self.git + #"(?:reset\b.*--hard|checkout\s+(?:.*\s)?(?:--|\.)(?:\s|$)|restore\b|rebase\b|branch\s+.*-D\b|stash\s+(?:drop|clear)|push\b.*(?:--force|\s-f\b)|commit\b.*--amend)"#
        case .publishes: Self.git + #"push\b|"# + Self.command + #"(?:gh\s+(?:pr|issue|release|repo|gist)\s+(?:create|merge|comment|edit|close|delete|review|upload)|(?:npm|pnpm|yarn|cargo)\s+publish)\b"#
        case .installs: Self.command + #"(?:(?:npm|pnpm|yarn|bun|brew|gem|cargo|apt|apt-get)\s+(?:i|install|add|remove|uninstall|upgrade)|(?:python\d?\s+-m\s+)?pip\d?\s+(?:install|uninstall)|npx|bunx|uvx)\b"#
        case .network: Self.command + #"(?:curl|wget|ssh|scp|sftp|gh)\s|"# + Self.git + #"(?:clone|fetch|pull|push)\b"#
        case .stopsPrograms: Self.command + #"(?:kill|pkill|killall)\s"#
        }
    }

    /// Where a program's name can stand: at the start, after a separator, or behind a word that runs another.
    private static let command = #"(?:^|[;&|(`{]|\b(?:sudo|then|do|else|time|env|nohup|exec|command|xargs(?:\s+-\S+)*)\s)\s*(?:\w+=\S*\s+)*(?:/\S*/)?"#
    private static let git = command + #"git\s+(?:-[Cc]\s+\S+\s+|--?\S+\s+)*"#

    private static let expressions: [(effect: RequestEffect, expression: NSRegularExpression)] = allCases.map {
        ($0, try! NSRegularExpression(pattern: $0.pattern, options: [.anchorsMatchLines]))
    }

    static func found(in request: AgentApproval.Request) -> [RequestEffect] {
        guard request.tool == "Bash" else { return [] }
        let range = NSRange(request.summary.startIndex..., in: request.summary)
        return expressions.filter { $0.expression.firstMatch(in: request.summary, range: range) != nil }.map(\.effect)
    }

    /// "可能會：刪除檔案、連線到網路", or nil when nothing stands out.
    static func sentence(for request: AgentApproval.Request, in language: SettingsLanguage) -> String? {
        let effects = found(in: request).map { language.text($0.title) }
        guard !effects.isEmpty else { return nil }
        return "⚠︎ " + language.format("可能會：%@", effects.joined(separator: language == .english ? ", " : "、"))
    }
}

extension AgentApproval.Request {
    /// What kind of thing is asked for. A tool Boughmate does not know keeps its own name.
    func title(in language: SettingsLanguage) -> String {
        switch tool {
        case "Bash": language.text("執行指令")
        case "Edit", "MultiEdit", "NotebookEdit", "apply_patch": language.text("修改檔案")
        case "Write": language.text("寫入檔案")
        case "Read": language.text("讀取檔案")
        case "WebFetch": language.text("讀取網頁")
        case "WebSearch": language.text("搜尋網路")
        default: tool
        }
    }

    /// Says how much there is to read, over a command that has a description above it.
    func commandHeading(in language: SettingsLanguage) -> String? {
        guard tool == "Bash", detail != nil else { return nil }
        let lines = summary.split(separator: "\n", omittingEmptySubsequences: false).count
        return lines > 1 ? language.format("完整指令，共 %@ 行", "\(lines)") : language.text("完整指令")
    }
}
