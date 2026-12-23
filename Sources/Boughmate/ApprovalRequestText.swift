import SwiftUI

/// Everything a request says, for the approval card: the tool, the agent's reason and the whole
/// command. It scrolls when it is longer than the card, and reports once its end has been on screen.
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
                    Text(verbatim: request.tool)
                        .font(.system(size: 11 * scale, weight: .bold))
                        .foregroundStyle(tint)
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

    private static let space = "approval request"

    private struct ContentEnd: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    /// The height the text takes at this width and normal size, so the card can make room first.
    static func height(_ request: AgentApproval.Request, width: CGFloat) -> CGFloat {
        let parts: [(String, NSFont)] = [
            (request.tool, .systemFont(ofSize: 11, weight: .bold)), (request.detail ?? "", .systemFont(ofSize: 11)),
            (request.summary, .monospacedSystemFont(ofSize: 11, weight: .regular))
        ].filter { !$0.0.isEmpty }
        let heights = parts.map { text, font in
            (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                                            attributes: [.font: font]).height.rounded(.up) + 1
        }
        return heights.reduce(0, +) + spacing * CGFloat(max(0, parts.count - 1))
    }
}
