import SwiftUI

enum NotchPetPose: String, CaseIterable, Identifiable {
    case sleep, idle, walk, run, mail, poke, cheer
    var id: Self { self }

    /// A pet file may leave these out, and the pet then does without them.
    var isOptional: Bool {
        switch self {
        case .sleep, .walk, .run, .mail: false
        case .idle, .poke, .cheer: true
        }
    }

    var title: String {
        switch self {
        case .sleep: "睡覺"
        case .idle: "醒著"
        case .walk: "走路"
        case .run: "跑步"
        case .mail: "叼信"
        case .poke: "戳一下"
        case .cheer: "歡呼"
        }
    }
}

struct NotchPetView: View {
    let pet: NotchPetDefinition
    let pose: NotchPetPose
    let diameter: CGFloat
    /// The badge wears the notch's own surface so it reads as part of the same panel.
    let theme: NotchBackgroundTheme
    var isPreview = false
    var animates = true
    /// Snow follows the notch's motion setting, not the pose, so it never freezes mid-fall.
    var animatesSurface = false
    var startsAt: Date? = nil
    /// Outlines the badge only when it has something to show, such as a waiting notice.
    var highlighted = false
    var hovering = false

    var body: some View {
        if pet.motion(pose) != nil {
            PetArtwork(pet: pet, pose: pose, animates: animates, startsAt: startsAt)
                .frame(width: diameter, height: diameter)
                .background {
                    NotchBackground(theme: theme, outline: Circle(), animateSnow: animatesSurface, isPreview: isPreview)
                }
                .overlay {
                    Circle()
                        .fill(.white.opacity(hovering ? 0.08 : 0))
                        .overlay { Circle().strokeBorder(.white.opacity(highlighted ? 0.32 : 0), lineWidth: 1) }
                        .allowsHitTesting(false)
                }
                .animation(.easeOut(duration: 0.15), value: hovering)
                .animation(.easeOut(duration: 0.2), value: highlighted)
                .accessibilityHidden(true)
        }
    }
}

/// A pet's pixels in one colour, drawn crisp at any size.
struct PetArtwork: View {
    let pet: NotchPetDefinition
    let pose: NotchPetPose
    var animates = true
    /// Plays the pose once from this moment instead of repeating it.
    var startsAt: Date? = nil
    var tint = Color.white
    /// Fills the frame and stands on its bottom edge, for a pet in a scene instead of a badge.
    var stands = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    // Spelled out for the CI toolchain, like the other views with private state.
    init(pet: NotchPetDefinition, pose: NotchPetPose, animates: Bool = true, startsAt: Date? = nil,
         tint: Color = .white, stands: Bool = false) {
        self.pet = pet
        self.pose = pose
        self.animates = animates
        self.startsAt = startsAt
        self.tint = tint
        self.stands = stands
    }

    var body: some View {
        if let motion = pet.motion(pose) { artwork(motion) }
    }

    private func artwork(_ motion: NotchPetDefinition.Motion) -> some View {
        let interval = motion.interval(for: pose)
        let moving = animates && !reduceMotion && motion.frames.count > 1
        return SteadyTimeline(every: interval, paused: !moving) { date in
            // A still cheer shows its end, on its feet and happy; it begins with a crouch.
            let frame: Int = if !moving {
                startsAt != nil ? motion.frames.count * 2 / 3 : pose == .cheer ? motion.frames.count - 1 : 0
            } else if let startsAt {
                min(motion.frames.count - 1, Int(max(0, date.timeIntervalSince(startsAt)) / interval))
            } else {
                abs(Int(date.timeIntervalSinceReferenceDate / interval) % motion.frames.count)
            }
            Canvas { drawing, size in
                // Every pose shares one scale from the union of all poses, so the pet keeps its size
                // between poses, while each pose centres its body so none sits off-centre.
                let shared = pet.artworkBounds
                let bounds = motion.artworkBounds
                guard !shared.isNull, !bounds.isNull else { return }
                // A continuous scale keeps the sprite proportional to the badge; snapping each edge
                // to device pixels keeps it crisp without stepping the whole sprite in half-point jumps.
                let unit = min(size.width, size.height) * (stands ? 1 : 0.8) / max(shared.width, shared.height)
                guard unit > 0 else { return }
                let scale = max(displayScale, 1)
                func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
                // Centre the body, then nudge it only as far as needed to keep the whole pose
                // (effects included) inside the badge.
                func origin(_ length: CGFloat, body: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
                    let inset = length * 0.06
                    let centred = length / 2 - body * unit
                    let lowest = inset - lower * unit, highest = length - inset - upper * unit
                    return lowest <= highest ? min(highest, max(lowest, centred)) : length / 2 - (lower + upper) / 2 * unit
                }
                let body = motion.bodyBounds
                let left = origin(size.width, body: body.midX, lower: bounds.minX, upper: bounds.maxX)
                let top = stands ? size.height - bounds.maxY * unit
                    : origin(size.height, body: body.midY, lower: bounds.minY, upper: bounds.maxY)
                var pixels = Path()
                for (y, row) in motion.frames[frame].enumerated() {
                    let minY = snap(top + CGFloat(y) * unit), maxY = snap(top + CGFloat(y + 1) * unit)
                    var runStart: Int?
                    for (x, pixel) in (row + ".").enumerated() {
                        if pixel == "#" {
                            if runStart == nil { runStart = x }
                        } else if let start = runStart {
                            let minX = snap(left + CGFloat(start) * unit), maxX = snap(left + CGFloat(x) * unit)
                            pixels.addRect(CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
                            runStart = nil
                        }
                    }
                }
                drawing.fill(pixels, with: .color(tint), style: FillStyle(antialiased: false))
            }
        }
    }
}

struct NotchPetBadge: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var status: SystemStatus
    @ObservedObject private var mood: NotchPetMood
    let diameter: CGFloat
    let theme: NotchBackgroundTheme
    let pet: NotchPetDefinition

    private var animatedMailID = State<String?>(wrappedValue: nil)
    /// The strain has lasted long enough to show; the pet runs for as long as it does.
    private var strained = State(wrappedValue: false)
    private var pokeStarted = State<Date?>(wrappedValue: nil)
    private var cheerStarted = State<Date?>(wrappedValue: nil)
    private var hovering = State(wrappedValue: false)

    // Spelled out: before Swift 6.4, a private property with a default value makes the
    // memberwise initializer private, and the Xcode 26 toolchain in CI rejects the call.
    init(controller: NotchController, status: SystemStatus, diameter: CGFloat, theme: NotchBackgroundTheme,
         pet: NotchPetDefinition) {
        _controller = ObservedObject(wrappedValue: controller)
        _status = ObservedObject(wrappedValue: status)
        _mood = ObservedObject(wrappedValue: controller.petMood)
        self.diameter = diameter
        self.theme = theme
        self.pet = pet
    }

    private var notice: NotchNotice? { controller.notices.current }
    private var mail: NotchNotice? { controller.notices.mail }

    /// Memory above this share of the total also makes the pet run. It is read in every sample
    /// already, so watching it costs no extra sampling.
    static let memoryWarningFraction = 0.8
    /// On battery, running stops below this charge, so a steady animation does not drain it further.
    static let runBatteryFloor = 0.2

    private var warning: Bool { Self.isStrained(status.snapshot) }

    private var pose: NotchPetPose {
        Self.pose(from: pet.poses, hasMail: mail != nil, isPoked: pokeStarted.wrappedValue != nil, isCheering: isCheering,
                  snapshot: status.snapshot, hasLastedLongEnough: strained.wrappedValue,
                  isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                  agentsAreWorking: !controller.activeAgentSessions.isEmpty, isAwake: mood.isAwake)
    }

    /// Out of sight, a cheer waits, since nobody would see it. Once begun it no longer runs out of time.
    private var isCheering: Bool {
        controller.isPanelInSight && (cheerStarted.wrappedValue != nil || mood.wantsToCheer())
    }

    /// A reading past the limit that makes the pet run. Without a sample, nothing is strained.
    static func isStrained(_ snapshot: SystemStatus.Snapshot?) -> Bool {
        guard let snapshot else { return false }
        let memoryFraction = snapshot.memory?.usedFraction ?? 0
        return (snapshot.cpu ?? 0) >= 0.9 || memoryFraction > memoryWarningFraction ||
            StatusTone.thermal(snapshot.thermal) == .critical || StatusTone.disk(snapshot.disk) == .critical
    }

    /// Picks the pose, first match wins, in the order of the table in docs/module/pet.md.
    /// `poses` are the ones the pet has; `hasLastedLongEnough` says the strain has held for the
    /// 4 seconds the pet waits.
    static func pose(from poses: [NotchPetPose], hasMail: Bool, isPoked: Bool, isCheering: Bool,
                     snapshot: SystemStatus.Snapshot?, hasLastedLongEnough: Bool, isLowPowerMode: Bool,
                     agentsAreWorking: Bool, isAwake: Bool) -> NotchPetPose {
        if hasMail { return .mail }
        if isPoked, poses.contains(.poke) { return .poke }
        if isCheering, poses.contains(.cheer) { return .cheer }
        // A nearly empty battery that is not charging puts the pet to sleep.
        if StatusTone.battery(snapshot?.battery) == .critical { return .sleep }
        if hasLastedLongEnough && isStrained(snapshot) && canRun(battery: snapshot?.battery, isLowPowerMode: isLowPowerMode) {
            return .run
        }
        if agentsAreWorking { return .walk }
        return isAwake && poses.contains(.idle) ? .idle : .sleep
    }

    /// Running animates without pause, so it waits for power: plugged in, or a battery at or
    /// above the floor, and Low Power Mode off.
    static func canRun(battery: SystemStatus.Battery?, isLowPowerMode: Bool) -> Bool {
        if isLowPowerMode { return false }
        guard let battery, battery.isOnBattery else { return true }
        return battery.fraction >= runBatteryFloor
    }

    /// The poses that play once count their frames from here.
    private func startsAt(_ pose: NotchPetPose) -> Date? {
        switch pose {
        case .poke: pokeStarted.wrappedValue
        case .cheer: cheerStarted.wrappedValue ?? .now
        default: nil
        }
    }

    var body: some View {
        let language = controller.settingsLanguage
        let selectedPose = pose
        let sprite = NotchPetView(pet: pet, pose: selectedPose, diameter: diameter,
                                  theme: theme,
                                  animates: controller.motion != .off && controller.isPanelInSight &&
                                      (selectedPose != .mail || animatedMailID.wrappedValue == mail?.badgeID),
                                  animatesSurface: controller.motion != .off && controller.isPanelInSight,
                                  startsAt: startsAt(selectedPose),
                                  highlighted: notice != nil,
                                  hovering: hovering.wrappedValue && (notice != nil || pet.motion(.poke) != nil))
        return Group {
            if notice != nil || pet.motion(.poke) != nil {
                Button {
                    if notice != nil {
                        pokeStarted.wrappedValue = nil
                        controller.openNotice()
                    } else {
                        pokeStarted.wrappedValue = .now
                        mood.stir()
                    }
                } label: {
                    sprite.contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { hovering.wrappedValue = $0 }
                .accessibilityLabel(language.text(pet.name))
                .accessibilityValue(notice?.title(in: language) ?? language.text(pet.label(for: selectedPose)))
                .help(language.text(notice == nil ? "戳一下" : "查看通知"))
            } else {
                sprite
                    // The pointer may have left while the pet was clickable; start fresh next time.
                    .onAppear { hovering.wrappedValue = false }
                    .accessibilityElement()
                    .accessibilityLabel(language.text(pet.name))
                    .accessibilityValue(language.text(pet.label(for: selectedPose)))
                    .help(language.text(pet.name))
            }
        }
        .task(id: pokeStarted.wrappedValue) {
            guard let start = pokeStarted.wrappedValue, let motion = pet.motion(.poke) else { return }
            do {
                try await Task.sleep(for: .seconds(motion.duration(for: .poke)))
            } catch { return }
            if pokeStarted.wrappedValue == start { pokeStarted.wrappedValue = nil }
        }
        .task(id: selectedPose == .cheer) {
            guard selectedPose == .cheer, let motion = pet.motion(.cheer) else { return }
            let start = Date.now
            cheerStarted.wrappedValue = start
            defer { if cheerStarted.wrappedValue == start { cheerStarted.wrappedValue = nil } }
            // Mail or a poke cuts it short. The pet then cheers afterwards instead.
            do { try await Task.sleep(for: .seconds(motion.duration(for: .cheer))) } catch { return }
            mood.cheered()
        }
        .task(id: mail?.badgeID) {
            guard let mail else { return }
            let remaining = 1.2 - Date().timeIntervalSince(mail.date)
            guard remaining > 0 else { return }
            let badgeID = mail.badgeID
            animatedMailID.wrappedValue = badgeID
            defer {
                if animatedMailID.wrappedValue == badgeID { animatedMailID.wrappedValue = nil }
            }
            try? await Task.sleep(for: .seconds(remaining))
        }
        .task(id: warning) {
            // A reading must stay past its limit for 4 seconds before the pet reacts.
            guard warning else {
                strained.wrappedValue = false
                return
            }
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            strained.wrappedValue = true
        }
    }
}
