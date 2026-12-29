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
            PetArtwork(pet: pet, pose: pose, animates: animates, startsAt: startsAt, isColored: true)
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

/// A pet's pixels in one colour or its own, drawn crisp at any size.
struct PetArtwork: View {
    let pet: NotchPetDefinition
    let pose: NotchPetPose
    var animates = true
    /// Plays the pose once from this moment instead of repeating it.
    var startsAt: Date? = nil
    var tint = Color.white
    /// Fills the frame and stands on its bottom edge, for a pet in a scene instead of a badge.
    var stands = false
    /// In the pet's own colours, if it has any, instead of the tint.
    var isColored = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    // Spelled out for the CI toolchain, like the other views with private state.
    init(pet: NotchPetDefinition, pose: NotchPetPose, animates: Bool = true, startsAt: Date? = nil,
         tint: Color = .white, stands: Bool = false, isColored: Bool = false) {
        self.pet = pet
        self.pose = pose
        self.animates = animates
        self.startsAt = startsAt
        self.tint = tint
        self.stands = stands
        self.isColored = isColored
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
                let scale = max(displayScale, 1)
                guard let place = PetPlacement(pet, pose: pose, frame: frame, in: size, stands: stands, scale: scale) else { return }
                func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
                let colors = isColored ? motion.colors : nil
                var pixels: [Character: Path] = [:]
                for (y, row) in (colors ?? motion.frames)[frame].enumerated() {
                    let minY = snap(place.top + CGFloat(y) * place.unit), maxY = snap(place.top + CGFloat(y + 1) * place.unit)
                    var start = 0, run: Character = "."
                    for (x, pixel) in (row + ".").enumerated() where pixel != run {
                        if run != "." {
                            let minX = snap(place.left + CGFloat(start) * place.unit), maxX = snap(place.left + CGFloat(x) * place.unit)
                            pixels[run, default: Path()].addRect(CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
                        }
                        start = x
                        run = pixel
                    }
                }
                for (letter, path) in pixels {
                    let color = colors == nil ? tint : pet.palette[letter] ?? tint
                    drawing.fill(path, with: .color(color), style: FillStyle(antialiased: false))
                }
            }
        }
    }
}

/// Where the pixels of a frame go: from the left and the top of the badge, or on the ground of a scene.
struct PetPlacement: Equatable {
    /// How large a pixel is. Every pose shares one scale from the union of all poses, so the pet keeps its
    /// size between them. In a badge it is continuous to stay proportional to the badge; snapping each edge to device
    /// pixels keeps the sprite crisp without stepping all of it in half-point jumps.
    let unit: CGFloat
    let left: CGFloat
    let top: CGFloat

    /// Every art pixel as many device pixels wide as the next, when that hardly changes the pet's size.
    /// On a coarse display a small pet would shrink too much, so it keeps its size instead.
    static func evenUnit(_ unit: CGFloat, scale: CGFloat) -> CGFloat {
        let even = (unit * scale).rounded() / scale
        return abs(even - unit) <= unit * 0.12 ? even : unit
    }

    init?(_ pet: NotchPetDefinition, pose: NotchPetPose, frame: Int, in size: CGSize, stands: Bool = false, scale: CGFloat = 1) {
        let shared = pet.artworkBounds
        guard let motion = pet.motion(pose), motion.frames.indices.contains(frame), !shared.isNull, !motion.artworkBounds.isNull else { return nil }
        let fitted = min(size.width, size.height) * (stands ? 1 : 0.8) / max(shared.width, shared.height)
        let unit = stands ? Self.evenUnit(fitted, scale: scale) : fitted
        guard unit > 0 else { return nil }
        let margin = 0.06
        // Centre the body, so no pose sits off-centre, then nudge it only as far as needed to keep the
        // whole pose (effects included) inside the badge.
        func origin(_ length: CGFloat, body: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
            let inset = length * margin
            let centred = length / 2 - body * unit
            let lowest = inset - lower * unit, highest = length - inset - upper * unit
            return lowest <= highest ? min(highest, max(lowest, centred)) : length / 2 - (lower + upper) / 2 * unit
        }
        func centred(_ motion: NotchPetDefinition.Motion) -> CGFloat {
            origin(size.height, body: motion.bodyBounds.midY, lower: motion.artworkBounds.minY, upper: motion.artworkBounds.maxY)
        }
        self.unit = unit
        left = origin(size.width, body: motion.bodyBounds.midX, lower: motion.artworkBounds.minX, upper: motion.artworkBounds.maxX)
        if stands {
            top = size.height - motion.artworkBounds.maxY * unit
        } else if pose == .cheer || pose == .poke, let standing = pet.motion(.idle) ?? pet.motion(.walk) {
            // These are mostly in the air, so their centre says nothing about the ground. They keep the one
            // the pet stands on before and after. Only a jump too high for the badge is lower, and still
            // not below the ground.
            let rows = motion.frames[frame].enumerated().filter { $0.element.contains("#") }.map(\.offset)
            let highest = CGFloat(rows.first ?? 0) * unit, lowest = CGFloat((rows.last ?? 0) + 1) * unit
            let stood = centred(standing), ground = stood + standing.artworkBounds.maxY * unit
            let jumped = max(stood, min(size.height * margin - highest, ground - lowest))
            top = min(size.height - lowest, max(-highest, jumped))
        } else {
            top = centred(motion)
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
                .accessibilityValue(notice.map { $0.title(in: language, form: controller.pendingApprovals[$0.sessionID]?.request.form) } ?? language.text(pet.label(for: selectedPose)))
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
