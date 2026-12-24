import SwiftUI

/// Everything a request says, for the approval card: the tool, the agent's reason, the whole
/// command and every line a file change would touch. It scrolls when it is longer than the card, and reports once its end has been on screen.
struct ApprovalRequestText: View {
    let request: AgentApproval.Request
    let tint: Color
    let scale: CGFloat
    let onSeenAll: () -> Void

    private static let spacing: CGFloat = 3

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(alignment: .leading, spacing: Self.spacing * scale) {
                    HStack(spacing: 6 * scale) {
                        Text(verbatim: request.tool).foregroundStyle(tint)
                        if let diff = request.diff { DiffCounts(diff: diff) }
                    }
                    .font(.system(size: 11 * scale, weight: .bold))
                    if let detail = request.detail {
                        Text(verbatim: detail)
                            .font(.system(size: 11 * scale))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    if !request.summary.isEmpty {
                        Text(verbatim: request.summary)
                            .font(.system(size: 11 * scale, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    if let diff = request.diff { changes(diff) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    GeometryReader { content in
                        Color.clear.preference(key: ContentEnd.self, value: content.frame(in: .named(Self.space)).maxY)
                    }
                }
            }
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(ContentEnd.self) { end in
                // Nothing is laid out yet at zero, which must not count as seen.
                if end > 0, viewport.size.height > 0, end <= viewport.size.height + 3 { onSeenAll() }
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

    private static let space = "approval request"

    private struct ContentEnd: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    /// The height the text takes at this width and normal size, so the card can make room first.
    static func height(_ request: AgentApproval.Request, width: CGFloat) -> CGFloat {
        let code = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        let parts: [(String, NSFont, CGFloat)] = [
            (request.tool, .systemFont(ofSize: 11, weight: .bold), width), (request.detail ?? "", .systemFont(ofSize: 11), width),
            (request.summary, code, width)
        ].filter { !$0.0.isEmpty }
        func measure(_ text: String, _ font: NSFont, _ width: CGFloat) -> CGFloat {
            (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                                            attributes: [.font: font]).height.rounded(.up) + 1
        }
        var height = parts.map(measure).reduce(0, +) + spacing * CGFloat(max(0, parts.count - 1))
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
