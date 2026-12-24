import Foundation

/// What has happened to the pet lately: whether it is still awake, and whether it has a finished
/// turn to cheer. The badge is rebuilt whenever the panel opens or closes, so this lives outside it.
@MainActor
final class NotchPetMood: ObservableObject {
    /// How long it sits awake after its last work, mail or poke.
    nonisolated static let awakeDuration: TimeInterval = 2 * 60
    /// Mail goes first, so a cheer may have to wait. A reply nobody opens leaves after a minute,
    /// which is still in time; much later, nobody would know what the pet is happy about.
    static let cheerPatience: TimeInterval = 90

    @Published private(set) var isAwake = false
    /// When an agent last finished a turn the pet has not cheered yet.
    @Published private(set) var uncheeredTurn: Date?

    /// Working or carrying mail. The time awake starts to run once it has nothing left to do.
    var isBusy = false {
        didSet { if oldValue != isBusy { stir() } }
    }

    private let awakeDuration: TimeInterval
    private var bedtime: Task<Void, Never>?

    init(awakeDuration: TimeInterval = NotchPetMood.awakeDuration) {
        self.awakeDuration = awakeDuration
    }

    deinit { bedtime?.cancel() }

    /// Something happened to the pet: it wakes up, or stays awake for the whole time again.
    func stir() {
        bedtime?.cancel()
        bedtime = nil
        if !isAwake { isAwake = true }
        guard !isBusy else { return }
        bedtime = Task { [weak self, awakeDuration] in
            do { try await Task.sleep(for: .seconds(awakeDuration)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.isAwake = false
        }
    }

    func turnFinished(at date: Date = .now) { uncheeredTurn = date }

    /// One cheer covers every turn that finished until it ended.
    func cheered() { uncheeredTurn = nil }

    func wantsToCheer(at now: Date = .now) -> Bool {
        uncheeredTurn.map { now.timeIntervalSince($0) < Self.cheerPatience } ?? false
    }
}

extension NotchController {
    func updatePetMood() { petMood.isBusy = notices.mail != nil || !agentSessions.isEmpty }
}
