import AppKit

/// A macOS system sound for an event, or silence.
enum AlertSound: String, CaseIterable {
    case none, pop, ping, glass, tink, purr, hero, submarine, bottle

    var title: String {
        switch self {
        case .none: "無"
        case .pop: "啵"
        case .ping: "叮"
        case .glass: "玻璃"
        case .tink: "輕敲"
        case .purr: "呼嚕"
        case .hero: "英雄"
        case .submarine: "潛水艇"
        case .bottle: "瓶子"
        }
    }

    /// The file name under /System/Library/Sounds.
    var systemName: String? { self == .none ? nil : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// The events that can make a sound, each with its own choice in Notifications settings.
enum AlertEvent: String, CaseIterable {
    case approval, reply, timer, meeting

    var title: String {
        switch self {
        case .approval: "需要批准"
        case .reply: "回覆完成"
        case .timer: "計時器時間到"
        case .meeting: "會議即將開始"
        }
    }

    var defaultSound: AlertSound {
        switch self {
        case .approval: .ping
        case .reply: .pop
        case .timer: .glass
        case .meeting: .tink
        }
    }

    var defaultsKey: String { "notifications.sound.\(rawValue)" }
}

/// The chosen sound for each event and the one switch over all of them. Settings observes this
/// directly, so choosing a sound redraws only its own section, not the whole panel.
@MainActor
final class AlertSoundPlayer: ObservableObject {
    private static let enabledKey = "notifications.soundsEnabled"

    private let defaults: UserDefaults
    @Published private(set) var sounds: [AlertEvent: AlertSound]
    /// One switch over every alert sound, also in the menu bar menu for a quick mute.
    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if !isEnabled { playing?.stop() }
            onEnabledChange?(isEnabled)
        }
    }
    /// Keeps the menu bar item's tick in step with the switch.
    var onEnabledChange: ((Bool) -> Void)?
    /// Held while it plays: a sound released mid-play stops.
    private var playing: NSSound?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        sounds = Dictionary(uniqueKeysWithValues: AlertEvent.allCases.map { event in
            (event, defaults.string(forKey: event.defaultsKey).flatMap(AlertSound.init(rawValue:)) ?? event.defaultSound)
        })
    }

    func sound(for event: AlertEvent) -> AlertSound { sounds[event] ?? event.defaultSound }

    func set(_ sound: AlertSound, for event: AlertEvent) {
        sounds[event] = sound
        defaults.set(sound.rawValue, forKey: event.defaultsKey)
    }

    /// Plays the event's chosen sound, cutting off one still playing so alerts never pile up.
    func play(_ event: AlertEvent) {
        guard isEnabled else { return }
        preview(sound(for: event))
    }

    /// Plays a sound even while the switch is off, as choosing one in Settings does.
    func preview(_ sound: AlertSound) {
        guard let name = sound.systemName, let source = NSSound(named: name),
              let copy = source.copy() as? NSSound else { return }
        playing?.stop()
        playing = copy
        copy.play()
    }
}
