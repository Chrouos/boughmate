import SwiftUI

/// Everything a request says, for the approval card. What someone can judge comes first: what kind of
/// thing it is, the agent's own words for it, and what stands out in the command. The whole command
/// and every line a file change would touch follow.
struct ApprovalRequestText: View, Equatable {
    let request: AgentApproval.Request
    let tint: Color
    let scale: CGFloat
    let language: SettingsLanguage
    let onSeenAll: () -> Void

    private static let spacing: CGFloat = 4

    nonisolated static func == (a: Self, b: Self) -> Bool { a.request == b.request && a.tint == b.tint && a.scale == b.scale && a.language == b.language }

    var body: some View {
        ReadThrough(onSeenAll: onSeenAll) {
            VStack(alignment: .leading, spacing: Self.spacing * scale) {
                HStack(spacing: 6 * scale) {
                    Text(verbatim: request.title(in: language)).foregroundStyle(tint)
                    if let diff = request.diff { DiffCounts(diff: diff) }
                }
                .font(.system(size: 11 * scale, weight: .bold))
                if let detail = request.detail {
                    Text(verbatim: detail)
                        .font(.system(size: 13 * scale, weight: .semibold))
                        .foregroundStyle(.white)
                }
                if let effects = RequestEffect.sentence(for: request, in: language) {
                    Text(verbatim: effects)
                        .font(.system(size: 11 * scale, weight: .semibold))
                        .foregroundStyle(StatusTone.warning.tint)
                }
                if let heading = request.commandHeading(in: language) {
                    Text(verbatim: heading)
                        .font(.system(size: 10 * scale, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, Self.headingInset * scale)
                }
                if !request.summary.isEmpty {
                    let isBelow = request.detail != nil
                    Text(verbatim: request.summary)
                        .font(.system(size: 11 * scale, design: .monospaced))
                        .foregroundStyle(.white.opacity(isBelow ? 0.7 : 0.9))
                }
                if let diff = request.diff { changes(diff) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Neighbouring lines of one kind are one block, so a long change stays a few views.
    private func changes(_ diff: String) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.blocks(diff).enumerated()), id: \.offset) { _, block in
                Text(verbatim: block.text)
                    .font(.system(size: 11 * scale, design: .monospaced))
                    .foregroundStyle(block.kind == "@" ? tint.opacity(0.85) : block.kind == " " ? .white.opacity(0.6) : .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Self.changeInset * scale)
                    .background(block.kind == "+" ? DiffCounts.added.opacity(0.2) : block.kind == "-" ? DiffCounts.removed.opacity(0.24) : .clear)
            }
        }
        .background(.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 5 * scale))
    }

    private static let changeInset: CGFloat = 5

    static func blocks(_ diff: String) -> [(kind: Character, text: String)] {
        var blocks: [(kind: Character, text: String)] = []
        for line in RequestDiff.split(diff) {
            let kind = line.first ?? " "
            if blocks.last?.kind == kind { blocks[blocks.count - 1].text += "\n" + line } else { blocks.append((kind, line)) }
        }
        return blocks
    }

    /// The height the text takes at this width and normal size, so the card can make room first.
    static func height(_ request: AgentApproval.Request, width: CGFloat, language: SettingsLanguage) -> CGFloat {
        lastHeight.value(for: Measured(content: Wording(request: request, language: language), width: width)) {
            measuredHeight(request, width: width, language: language)
        }
    }

    private static var lastHeight = LastResult<Measured<Wording>, CGFloat>()

    private struct Wording: Equatable {
        let request: AgentApproval.Request
        let language: SettingsLanguage
    }

    private static let headingInset: CGFloat = 4

    private static func measuredHeight(_ request: AgentApproval.Request, width: CGFloat, language: SettingsLanguage) -> CGFloat {
        let code = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        let parts: [(String, NSFont, CGFloat)] = [
            (request.title(in: language), .systemFont(ofSize: 11, weight: .bold), width),
            (request.detail ?? "", .systemFont(ofSize: 13, weight: .semibold), width),
            (RequestEffect.sentence(for: request, in: language) ?? "", .systemFont(ofSize: 11, weight: .semibold), width),
            (request.commandHeading(in: language) ?? "", .systemFont(ofSize: 10, weight: .medium), width),
            (request.summary, code, width)
        ].filter { !$0.0.isEmpty }
        func measure(_ text: String, _ font: NSFont, _ width: CGFloat) -> CGFloat {
            CardText.height(NSAttributedString(string: text, attributes: [.font: font]), width: width)
        }
        var height = parts.map(measure).reduce(0, +) + spacing * CGFloat(max(0, parts.count - 1))
        if request.commandHeading(in: language) != nil { height += headingInset }
        if let diff = request.diff {
            // Measured block by block, as they are drawn, since each rounds up on its own.
            height += spacing + blocks(diff).map { measure($0.text, code, width - changeInset * 2) }.reduce(0, +)
        }
        return height
    }
}

/// "+3 −1": how many lines a change adds and removes.
struct DiffCounts: View {
    let diff: String

    static let added = Color(red: 0.4, green: 0.85, blue: 0.55)
    static let removed = Color(red: 1, green: 0.45, blue: 0.42)

    var body: some View {
        let counts = RequestDiff.counts(diff)
        HStack(spacing: 4) {
            if counts.added > 0 { Text(verbatim: "+\(counts.added)").foregroundStyle(Self.added) }
            if counts.removed > 0 { Text(verbatim: "−\(counts.removed)").foregroundStyle(Self.removed) }
        }
        .monospacedDigit()
    }
}

/// The last result of slow work. The card is asked for its height with every change in the app, such
/// as each step of any agent, while the text on it stays the same.
struct LastResult<Key: Equatable, Value> {
    private var last: (key: Key, value: Value)?

    mutating func value(for key: Key, _ make: () -> Value) -> Value {
        if let last, last.key == key { return last.value }
        let value = make()
        last = (key, value)
        return value
    }
}

struct Measured<Content: Equatable>: Equatable {
    let content: Content
    let width: CGFloat
}

enum CardText {
    /// The height a card's text takes at this width, so the card can make room before it is drawn.
    static func height(_ text: NSAttributedString, width: CGFloat) -> CGFloat {
        text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                          options: [.usesLineFragmentOrigin, .usesFontLeading]).height.rounded(.up) + 1
    }
}

/// Text that scrolls when it is longer than the card, and reports once its end has been on screen.
struct ReadThrough<Content: View>: View {
    let onSeenAll: () -> Void
    let content: Content

    init(onSeenAll: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.onSeenAll = onSeenAll
        self.content = content()
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        GeometryReader { content in
                            Color.clear.preference(key: ContentEnd.self, value: content.frame(in: .named(space)).maxY)
                        }
                    }
            }
            .coordinateSpace(name: space)
            .onPreferenceChange(ContentEnd.self) { end in
                // Nothing is laid out yet at zero, which must not count as seen.
                if end > 0, viewport.size.height > 0, end <= viewport.size.height + 3 { onSeenAll() }
            }
        }
    }

    private var space: String { "card text" }
}

private struct ContentEnd: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
