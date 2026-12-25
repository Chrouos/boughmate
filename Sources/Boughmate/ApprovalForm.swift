import Foundation

/// A Claude Code request that takes more than yes or no: questions to answer, or a plan to accept.
///
/// Read strictly. A field Boughmate does not know could change what an answer means, such as
/// permissions a plan would grant or a preview an option comes with, so such a request stays in
/// the terminal, which shows all of it.
enum ApprovalForm: Equatable {
    struct Question: Equatable {
        struct Option: Equatable {
            let label: String
            let detail: String
        }

        let text: String
        /// Claude's word or two for what the question is about.
        let topic: String
        let options: [Option]
        let allowsMany: Bool
    }

    case questions([Question])
    /// The plan's whole text.
    case plan(String)

    static let questionTool = "AskUserQuestion"
    static let planTool = "ExitPlanMode"

    init?(tool: String, input: [String: Any]) {
        switch tool {
        case Self.questionTool:
            // Metadata says where the question came from; an answer already there would be somebody else's.
            guard Set(input.keys).isSubset(of: ["questions", "metadata"]),
                  let questions = Self.questions(input["questions"]) else { return nil }
            self = .questions(questions)
        case Self.planTool:
            guard Set(input.keys).isSubset(of: ["plan", "planFilePath"]),
                  let plan = Self.text(input["plan"]) else { return nil }
            self = .plan(plan)
        default: return nil
        }
    }

    private static func text(_ value: Any?) -> String? {
        guard let text = value as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    /// Claude Code asks up to four questions with up to four options each. Answers go back by the
    /// text of the question and the label, so neither may stand for two things.
    private static func questions(_ value: Any?) -> [Question]? {
        guard let items = value as? [[String: Any]], (1...4).contains(items.count) else { return nil }
        let questions = items.compactMap { item -> Question? in
            guard Set(item.keys).isSubset(of: ["question", "header", "options", "multiSelect"]),
                  let text = text(item["question"]), let choices = item["options"] as? [[String: Any]],
                  (1...4).contains(choices.count),
                  let topic = item["header", default: ""] as? String,
                  let allowsMany = item["multiSelect", default: false] as? Bool else { return nil }
            let options = choices.compactMap { choice -> Question.Option? in
                guard Set(choice.keys).isSubset(of: ["label", "description"]),
                      let label = Self.text(choice["label"]),
                      let detail = choice["description", default: ""] as? String else { return nil }
                return Question.Option(label: label, detail: detail)
            }
            guard options.count == choices.count, Set(options.map(\.label)).count == options.count else { return nil }
            return Question(text: text, topic: topic, options: options, allowsMany: allowsMany)
        }
        guard questions.count == items.count, Set(questions.map(\.text)).count == questions.count else { return nil }
        return questions
    }

    /// What it says, for a place with no room for the form itself.
    var summary: String {
        switch self {
        case .questions(let questions): questions.map(\.text).joined(separator: "\n")
        case .plan(let plan): plan
        }
    }

    /// Said after the agent's or the project's name.
    var title: String {
        switch self {
        case .questions: "提問"
        case .plan: "提出計畫"
        }
    }

    // MARK: On the socket

    /// The same fields the tool has, so both ends read them with the same rules.
    var message: [String: Any] {
        switch self {
        case .questions(let questions):
            ["tool": Self.questionTool, "input": ["questions": questions.map { question in
                ["question": question.text, "header": question.topic, "multiSelect": question.allowsMany,
                 "options": question.options.map { ["label": $0.label, "description": $0.detail] }] as [String: Any]
            }]]
        case .plan(let plan): ["tool": Self.planTool, "input": ["plan": plan]]
        }
    }

    init?(message: [String: Any]) {
        guard let tool = message["tool"] as? String, let input = message["input"] as? [String: Any] else { return nil }
        self.init(tool: tool, input: input)
    }

    // MARK: Answers

    /// The answers as Claude Code takes them, or nil when the choices do not answer every question.
    static func answers(_ choices: [[Int]], to questions: [Question]) -> [String: String]? {
        guard choices.count == questions.count else { return nil }
        var answers: [String: String] = [:]
        for (question, chosen) in zip(questions, choices) {
            guard !chosen.isEmpty, question.allowsMany || chosen.count == 1,
                  chosen.allSatisfy(question.options.indices.contains) else { return nil }
            answers[question.text] = Set(chosen).sorted().map { question.options[$0].label }.joined(separator: ", ")
        }
        return answers
    }

    /// Claude Code accepts the plan file as it is at that moment, not the text it sent with the
    /// request. Someone can edit the file from the terminal while the card shows the old text.
    static func isPlanUnchanged(_ input: [String: Any]) -> Bool {
        guard let path = input["planFilePath"] else { return true }
        guard let path = path as? String, let plan = input["plan"] as? String,
              let file = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        return file.trimmingCharacters(in: .whitespacesAndNewlines) == plan.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The options chosen on the card so far, and the question it shows.
struct QuestionDraft: Equatable {
    private(set) var step = 0
    private(set) var choices: [[Int]]

    init(_ questions: [ApprovalForm.Question]) { choices = questions.map { _ in [] } }

    var isComplete: Bool { choices.allSatisfy { !$0.isEmpty } }
    var isLast: Bool { step == choices.count - 1 }
    var isBegun: Bool { choices.contains { !$0.isEmpty } }

    /// Chooses one, or adds and removes one where several can go together. Choosing the only
    /// answer a question takes moves on to the next question.
    mutating func choose(_ option: Int, of question: ApprovalForm.Question) {
        guard question.options.indices.contains(option), choices.indices.contains(step) else { return }
        if question.allowsMany {
            if let chosen = choices[step].firstIndex(of: option) { choices[step].remove(at: chosen) } else { choices[step].append(option) }
        } else {
            choices[step] = [option]
            move(by: 1)
        }
    }

    mutating func move(by steps: Int) {
        guard choices.indices.contains(step + steps), steps < 0 || !choices[step].isEmpty else { return }
        step += steps
    }
}
