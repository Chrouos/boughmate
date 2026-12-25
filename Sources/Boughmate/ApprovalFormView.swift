import SwiftUI

/// One of Claude's questions on the approval card, with its options as buttons.
struct QuestionForm: View {
    let question: ApprovalForm.Question
    let chosen: [Int]
    /// "2/3" when there are several questions.
    let place: (step: Int, count: Int)?
    /// A click answers at once, so there is no choice to mark.
    let answersAtOnce: Bool
    let tint: Color
    let scale: CGFloat
    let language: SettingsLanguage
    let onSeenAll: () -> Void
    let choose: (Int) -> Void

    private static let spacing: CGFloat = 5
    private static let optionInset = CGSize(width: 9, height: 6)
    private static let markWidth: CGFloat = 19
    private static let topicSize: CGFloat = 11, questionSize: CGFloat = 12, labelSize: CGFloat = 12, detailSize: CGFloat = 11

    var body: some View {
        ReadThrough(onSeenAll: onSeenAll) {
            VStack(alignment: .leading, spacing: Self.spacing * scale) {
                if let topLine {
                    Text(verbatim: topLine)
                        .font(.system(size: Self.topicSize * scale, weight: .bold))
                        .foregroundStyle(tint)
                        .accessibilityLabel(Text(verbatim: spokenTopLine))
                }
                Text(verbatim: question.text)
                    .font(.system(size: Self.questionSize * scale, weight: .semibold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    button(option, isChosen: chosen.contains(index)) { choose(index) }
                }
            }
        }
    }

    private var topLine: String? {
        let parts = [question.topic, place.map { "\($0.step + 1)/\($0.count)" } ?? "",
                     question.allowsMany ? language.text("可複選") : ""].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var spokenTopLine: String {
        [question.topic, place.map { language.format("第 %d 題，共 %d 題", $0.step + 1, $0.count) } ?? "",
         question.allowsMany ? language.text("可複選") : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func button(_ option: ApprovalForm.Question.Option, isChosen: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8 * scale, style: .continuous)
        return Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !answersAtOnce {
                    Image(systemName: question.allowsMany ? (isChosen ? "checkmark.square.fill" : "square")
                          : (isChosen ? "largecircle.fill.circle" : "circle"))
                        .font(.system(size: 12 * scale, weight: .semibold))
                        .foregroundStyle(isChosen ? ApprovalCard.allowTint : .white.opacity(0.6))
                        .frame(width: Self.markWidth * scale, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 1 * scale) {
                    Text(verbatim: option.label)
                        .font(.system(size: Self.labelSize * scale, weight: .semibold))
                        .foregroundStyle(.white)
                    if !option.detail.isEmpty {
                        Text(verbatim: option.detail)
                            .font(.system(size: Self.detailSize * scale))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Self.optionInset.width * scale)
            .padding(.vertical, Self.optionInset.height * scale)
            .hoverHighlight(shape, resting: 0.1, hover: 0.14)
            .overlay {
                if isChosen { shape.strokeBorder(ApprovalCard.allowTint.opacity(0.8), lineWidth: 1.2 * scale).allowsHitTesting(false) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: option.label))
        .accessibilityValue(Text(verbatim: option.detail))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The height the question takes at this width and normal size.
    static func height(_ question: ApprovalForm.Question, width: CGFloat) -> CGFloat {
        func measure(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, _ width: CGFloat) -> CGFloat {
            CardText.height(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]), width: width)
        }
        let inner = width - optionInset.width * 2 - markWidth
        let options = question.options.map { option in
            measure(option.label, labelSize, .semibold, inner) + optionInset.height * 2
                + (option.detail.isEmpty ? 0 : 1 + measure(option.detail, detailSize, .regular, inner))
        }
        return measure("0", topicSize, .bold, width) + measure(question.text, questionSize, .semibold, width)
            + options.reduce(0, +) + spacing * CGFloat(options.count + 1)
    }
}

/// Claude's plan on the approval card. Headings, code and bold are drawn as such; everything else,
/// links and comments included, stays as written, so the card hides nothing that would be accepted.
struct PlanText: View, Equatable {
    let plan: String
    let scale: CGFloat
    let onSeenAll: () -> Void

    /// The line under the plan that says what accepting does, with the space above it.
    static let noteHeight: CGFloat = 20
    private static let spacing: CGFloat = 5
    private static let codeInset: CGFloat = 6

    nonisolated static func == (a: Self, b: Self) -> Bool { a.plan == b.plan && a.scale == b.scale }

    var body: some View {
        ReadThrough(onSeenAll: onSeenAll) {
            VStack(alignment: .leading, spacing: Self.spacing * scale) {
                ForEach(Array(Self.blocks(plan).enumerated()), id: \.offset) { _, block in
                    text(block)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func text(_ block: Block) -> some View {
        let drawn = block.runs.reduce(Text(verbatim: "")) { text, run in
            text + Text(verbatim: run.text)
                .font(.system(size: Self.size(block.kind) * scale, weight: run.isBold ? .bold : .regular,
                              design: run.isCode ? .monospaced : .default))
        }
        .foregroundStyle(.white.opacity(block.kind == .heading ? 1 : 0.88))
        if block.kind == .code {
            drawn
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Self.codeInset * scale)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5 * scale))
        } else {
            drawn
        }
    }

    struct Block: Equatable {
        enum Kind { case heading, body, code }
        struct Run: Equatable {
            let text: String
            var isBold = false
            var isCode = false
        }

        let kind: Kind
        var runs: [Run]
    }

    private static func size(_ kind: Block.Kind) -> CGFloat { kind == .heading ? 13 : kind == .code ? 11 : 12 }

    /// Neighbouring lines of one kind are one block. A blank line only separates blocks.
    static func blocks(_ plan: String) -> [Block] {
        var blocks: [Block] = []
        var continues = false, fenced = false
        for line in plan.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                fenced.toggle()
                // What follows the marks can be more than a language, and then it is kept.
                let rest = trimmed.dropFirst(3)
                if rest.contains(" ") || rest.contains("`") { blocks.append(Block(kind: .code, runs: [.init(text: line, isCode: true)])) }
                continues = false
                continue
            }
            let kind: Block.Kind
            let runs: [Block.Run]
            if fenced || trimmed.hasPrefix("|") {
                kind = .code
                runs = [.init(text: line, isCode: true)]
            } else if trimmed.isEmpty {
                continues = false
                continue
            } else if let heading = trimmed.wholeMatch(of: #/#{1,6} +(.+)/#) {
                kind = .heading
                runs = [.init(text: String(heading.1), isBold: true)]
                continues = false
            } else {
                kind = .body
                runs = inline(line)
            }
            if continues, blocks.last?.kind == kind {
                blocks[blocks.count - 1].runs += [.init(text: "\n")] + runs
            } else {
                blocks.append(Block(kind: kind, runs: runs))
            }
            continues = kind != .heading
        }
        return blocks
    }

    /// Splits a line at its `code` and **bold**. Bold starts with a word, so a glob such as **/*.swift stays whole.
    private static func inline(_ line: String) -> [Block.Run] {
        var runs: [Block.Run] = []
        var rest = Substring(line)
        while let match = rest.firstMatch(of: #/`([^`]+)`|\*\*([\p{L}\p{N}][^*`]*)\*\*/#) {
            if match.range.lowerBound > rest.startIndex { runs.append(.init(text: String(rest[..<match.range.lowerBound]))) }
            if let code = match.1 { runs.append(.init(text: String(code), isCode: true)) }
            if let bold = match.2 { runs.append(.init(text: String(bold), isBold: true)) }
            rest = rest[match.range.upperBound...]
        }
        if !rest.isEmpty { runs.append(.init(text: String(rest))) }
        return runs
    }

    /// The height the plan takes at this width and normal size.
    static func height(_ plan: String, width: CGFloat) -> CGFloat {
        lastHeight.value(for: Measured(content: plan, width: width)) { measuredHeight(plan, width: width) }
    }

    private static var lastHeight = LastResult<Measured<String>, CGFloat>()

    private static func measuredHeight(_ plan: String, width: CGFloat) -> CGFloat {
        let blocks = blocks(plan)
        return blocks.map { block in
            let text = NSMutableAttributedString()
            for run in block.runs {
                let size = size(block.kind), weight: NSFont.Weight = run.isBold ? .bold : .regular
                text.append(NSAttributedString(string: run.text, attributes: [
                    .font: run.isCode ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)]))
            }
            let inset = block.kind == .code ? codeInset : 0
            return CardText.height(text, width: width - inset * 2) + inset * 2
        }.reduce(0, +) + spacing * CGFloat(max(0, blocks.count - 1))
    }
}
