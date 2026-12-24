import SwiftUI

/// Pixel art as rows of letters, each a colour; a dot is empty.
struct PixelArt {
    let rows: [String]
    let colors: [Character: Color]

    var width: Int { rows.map(\.count).max() ?? 0 }

    /// Draws with its feet on `y`, raised by `lift`, and its middle on `x`.
    func draw(in drawing: GraphicsContext, x: CGFloat, y: CGFloat, unit: CGFloat, lift: CGFloat = 0) {
        let left = ((x - CGFloat(width) * unit / 2) * 2).rounded() / 2
        for (row, line) in rows.enumerated() {
            let top = y - lift - CGFloat(rows.count - row) * unit
            for (column, letter) in line.enumerated() {
                guard let color = colors[letter] else { continue }
                drawing.fill(Path(CGRect(x: left + CGFloat(column) * unit, y: top, width: unit, height: unit)),
                             with: .color(color), style: FillStyle(antialiased: false))
            }
        }
    }
}

private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
    Color(red: red / 255, green: green / 255, blue: blue / 255)
}

/// What an agent fights. It changes with every turn and says nothing about the work. The bestiary
/// lists the kinds in this order and saves them by these names.
enum Foe: String, CaseIterable {
    case blueSlime, pinkSlime, bat, mushroom, ghost, golem, goldSlime, dragon

    /// The same one from the turn's first step to its last, so the monster that falls is the one that stood there.
    static func pick(for session: AgentSession) -> Self {
        if session.facesBoss { return .dragon }
        let roll = Int(QuestLayout.hash(session.id + "\(Int(session.started.timeIntervalSince1970))") >> 8)
        // Rare enough to be worth pointing at.
        if roll % 24 == 0 { return .goldSlime }
        return [.blueSlime, .bat, .golem, .mushroom, .ghost, .pinkSlime][roll % 6]
    }

    var flies: Bool { self == .bat || self == .ghost }

    var name: String {
        switch self {
        case .blueSlime: "藍色史萊姆"
        case .pinkSlime: "粉紅史萊姆"
        case .bat: "蝙蝠"
        case .mushroom: "蘑菇怪"
        case .ghost: "幽靈"
        case .golem: "石頭人"
        case .goldSlime: "金色史萊姆"
        case .dragon: "巨龍"
        }
    }

    var art: PixelArt {
        let dark = rgb(24, 20, 30)
        func coat(_ main: Color, _ shade: Color, _ light: Color) -> [Character: Color] {
            ["#": main, "s": shade, "l": light, "o": dark, "w": .white]
        }
        switch self {
        case .blueSlime:
            return PixelArt(rows: Self.slime, colors: coat(rgb(92, 178, 232), rgb(52, 122, 186), rgb(190, 232, 255)))
        case .pinkSlime:
            return PixelArt(rows: Self.slime, colors: coat(rgb(236, 118, 136), rgb(178, 70, 98), rgb(255, 204, 210)))
        case .goldSlime:
            return PixelArt(rows: ["...l..#..l..#...", "...##.##.##.#..."] + Self.slime,
                            colors: coat(rgb(248, 200, 78), rgb(196, 138, 40), rgb(255, 244, 180)))
        case .bat:
            return PixelArt(rows: ["......#..#......", "##....####....##", "####.######.####", "#####wo##wo#####", "################",
                                   "ss.ss######ss.ss", "......#ww#......", ".......ss......."],
                            colors: coat(rgb(166, 118, 214), rgb(108, 72, 158), .white))
        case .golem:
            return PixelArt(rows: ["....llllll......", "...########.....", "...#oo##oo#.....", "...########.....", ".lll##ss##lll...",
                                   "####l####l####..", "###s######s###..", "###.######.###..", "###.##ss##.###..", "ss..###.###.ss..",
                                   "....###.###.....", "...ssss.ssss...."],
                            colors: coat(rgb(142, 146, 162), rgb(92, 96, 114), rgb(188, 192, 204)))
        case .mushroom:
            return PixelArt(rows: ["....########....", "..##ww####w###..", ".###ww######ww#.", "########ww###w##", "#ww#####ww######",
                                   "ssssssssssssssss", "...llllllllll...", "...lolllloll....", "...llllllllll...", "....lllooll.....",
                                   "....ll...ll....."],
                            colors: coat(rgb(210, 82, 70), rgb(148, 48, 52), rgb(240, 220, 190)))
        case .ghost:
            return PixelArt(rows: [".....######.....", "...##########...", "..############..", "..#oo###oo####..", "..#oo###oo####..",
                                   "..############..", "..####oo######..", "..###########ss.", "..###########ss.", "..##.###.###.s..",
                                   "...#..#...#....."],
                            colors: coat(rgb(222, 230, 250), rgb(158, 172, 214), .white))
        case .dragon:
            return PixelArt(rows: ["....l...l.................", "....##.##.........ss......", "...########.....ssss......", "..###wo####...sssss#s.....",
                                   ".###########.sssss##ss....", "########s###sssss###sss...", "w#w#w##.####ssss####ssss..", "..#####.####sss#####.s.ss.",
                                   ".......#####s#######......", "......##############......", ".....##llll##########.....", ".....#lllll###########...l",
                                   ".....#llll#############.##", "......#lll#####..#########", "......####.####...######..", "......###...###...........",
                                   ".....l###..l###..........."],
                            colors: coat(rgb(206, 72, 70), rgb(140, 42, 60), rgb(246, 196, 120)))
        }
    }

    private static let slime = ["......####......", "....########....", "...#ll#######...", "..#ll#########..", "..#####o###o##..",
                                ".######o###o###.", ".##############.", "################", "s##############s", ".ssssssssssssss."]
}

/// What an agent holds follows the kind of tool it uses.
enum Weapon: Equatable {
    case sword, staff, lens

    init(_ kind: AgentActivity.Kind?) {
        self = switch kind {
        case .read, .search, .web: .lens
        case .run, .tool: .staff
        default: .sword
        }
    }

    var art: PixelArt {
        let wood = rgb(134, 92, 58), steel = rgb(222, 230, 244), dim = rgb(150, 162, 186), gold = rgb(246, 194, 84)
        return switch self {
        case .sword:
            PixelArt(rows: [".......ww", "......wws", ".....wws.", "....wws..", "g..wws...", "ggwws....", ".ggs.....", ".bgg.....", "b..g....."],
                     colors: ["w": steel, "s": dim, "g": gold, "b": wood])
        case .staff:
            PixelArt(rows: ["....www", "...wccc", "...wccc", "...bccc", "..b.b..", "..b....", ".b.....", ".b.....", "b......"],
                     colors: ["w": .white, "c": rgb(104, 214, 226), "b": wood])
        case .lens:
            PixelArt(rows: ["...gggg.", "..gwccg.", "..gcccg.", "..gcccg.", "..ggggg.", ".bb.....", "bb......", "b......."],
                     colors: ["w": .white, "c": rgb(150, 206, 236), "g": gold, "b": wood])
        }
    }
}

/// The monster and the weapon between it and the agent, until the last blow of a win.
struct Duel: View {
    let foe: Foe
    /// A party's boss breathes fire instead.
    let weapon: Weapon?
    let isBack: Bool
    let foeOffset: CGFloat
    let fights: Bool
    /// The agent's walk from the camp. Its weapon comes along, and the monster shows up to meet it.
    let arrival: QuestWalk?
    let win: QuestWin?

    var body: some View {
        let unit: CGFloat = isBack ? 1.5 : 2, reach = unit * 14
        ZStack(alignment: .bottomLeading) {
            Color.clear
            // Alone before a boss there is less room than a party has.
            FoeSprite(foe: foe, unit: foe == .dragon && weapon != nil ? unit - 0.5 : unit, reach: reach, back: reach * 0.5, moves: fights,
                      entrance: arrival.map(SpriteMotion.appear), win: win)
                // The dragon takes the place of another monster at its own size.
                .id(foe)
                .frame(width: 0, alignment: .center)
                .offset(x: foeOffset, y: foe.flies && (win == nil || fights) ? -6 : 0)
            // Won and at rest, there is nothing left to fight with.
            if let weapon, win == nil || fights {
                let wide = CGFloat(weapon.art.width) * unit, left = (isBack ? 21 : 26) - wide / 2
                let motion = win.map { SpriteMotion.lastSwing(reach, jump: reach * 0.5, win: $0) } ?? .swing(reach)
                // It turns around the grip, so that is where the animal holds it.
                let grip = CGPoint(x: left + wide * motion.anchor.x, y: unit * 5 + CGFloat(weapon.art.rows.count) * unit * motion.anchor.y)
                MovingSprite(key: [AnyHashable("\(weapon)"), unit], motion: motion, entrance: arrival.map { .arrive($0, held: grip) }, moves: fights) {
                    PixelSprite(art: weapon.art, unit: unit)
                }
                .offset(x: left, y: -unit * 5)
            }
            if win == nil {
                let absent = arrival.map(SpriteMotion.absent)
                if weapon != nil {
                    MovingSprite(key: unit, motion: .burst, entrance: absent, moves: fights, isEffect: true) { PixelSprite(art: .sparks, unit: unit) }
                        .offset(x: foeOffset - 13 * unit, y: -unit * 4)
                } else {
                    MovingSprite(key: unit, motion: .breath, entrance: absent, moves: fights, isEffect: true) { PixelSprite(art: .flame, unit: unit) }
                        .offset(x: foeOffset - 46, y: -14)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// A monster that takes blows, and once it is beaten tumbles into a puff. At rest a beaten one is
/// only the puff, so a still picture tells the same story.
struct FoeSprite: View {
    let foe: Foe
    let unit: CGFloat
    let reach: CGFloat
    /// How far the last blow throws it.
    let back: CGFloat
    let moves: Bool
    var entrance: SpriteMotion?
    let win: QuestWin?

    var body: some View {
        ZStack(alignment: .bottom) {
            if win == nil || moves {
                MovingSprite(key: [AnyHashable(foe), unit], motion: win.map { .fall(back: back, up: reach * 0.4, win: $0) } ?? .recoil(reach, flies: foe.flies),
                             entrance: entrance, moves: moves) {
                    PixelSprite(art: foe.art, unit: unit)
                }
            }
            if let win {
                MovingSprite(key: unit, motion: .puff(reach, win: win), moves: moves) { PixelSprite(art: .puff, unit: max(1, unit - 0.5)) }
                    .offset(x: moves ? back * 0.8 : 0)
            }
        }
        .fixedSize()
    }
}

extension PixelArt {
    static let puff = PixelArt(rows: [".....www........", "...wwwwwww.www..", "..wwwwwwwwwwwww.", ".wwwwlwwwwwwwwww", "wwwwllwwwwlwwwww",
                                      "wwwlllwwwllwwwl.", ".wwllllwllllwll.", "..lllllllllllll.", "...llll..llll..."],
                               colors: ["w": rgb(236, 238, 246), "l": rgb(170, 178, 204)])
    static let star = PixelArt(rows: ["...l...", "...w...", "..www..", "lwwwwwl", "..www..", "...w...", "...l..."],
                               colors: ["w": .white, "l": rgb(255, 244, 200)])
    private static let hot: [Character: Color] = ["w": rgb(255, 250, 220), "y": rgb(255, 232, 150), "o": rgb(250, 146, 60)]
    static let sparks = PixelArt(rows: ["y..y..y", ".y...y.", "...w...", "y.www.y", "...w...", ".y...y.", "y..y..y"], colors: hot)
    static let slash = PixelArt(rows: ["yy...", ".yy..", "..wy.", "..wwy", "..wwy", "..wwy", "..wy.", ".yy..", "yy..."], colors: hot)
    static let flame = PixelArt(rows: ["...oo..oo.", ".ooyyooyyo", "ooyywwyywy", ".ooyyooyyo", "...oo..oo."], colors: hot)
}

/// Green crosses rising from whoever recovers at the tent.
struct Healing: View {
    let rises: Bool

    var body: some View {
        SteadyTimeline(every: 0.4, paused: !rises) { date in
            let step = rises ? Int(date.timeIntervalSinceReferenceDate / 0.4) : 1
            Canvas { drawing, size in
                for index in 0..<3 {
                    let age = (step + index * 2) % 6
                    let x = [6, 20, 34][index] as CGFloat, y = size.height - 6 - CGFloat(age) * 3
                    let color = rgb(126, 232, 140).opacity(1 - Double(age) / 7)
                    drawing.fill(Path(CGRect(x: x, y: y + 2, width: 6, height: 2)), with: .color(color))
                    drawing.fill(Path(CGRect(x: x + 2, y: y, width: 2, height: 6)), with: .color(color))
                }
            }
        }
        .frame(width: 44, height: 28)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The night, the road to the castle and the camp, drawn once for each turn's surprise. Whoever is out
/// there comes and goes above it.
struct QuestScene: View, Equatable {
    let showsField: Bool
    let event: QuestEvent?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.showsField == rhs.showsField && lhs.event == rhs.event }

    var body: some View {
        Canvas { drawing, size in
            var scene = Painter(drawing: drawing, size: size)
            scene.paint(showsField: showsField, event: event)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private struct Painter {
        let drawing: GraphicsContext
        let size: CGSize
        /// The same grass and stars every time the scene is drawn.
        var seed: UInt64 = 11

        mutating func random() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 40) / CGFloat(1 << 24)
        }

        func pixel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
            func snap(_ value: CGFloat) -> CGFloat { (value / 2).rounded() * 2 }
            drawing.fill(Path(CGRect(x: snap(x), y: snap(y), width: snap(width), height: snap(height))), with: .color(color),
                         style: FillStyle(antialiased: false))
        }

        func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ opacity: Double) {
            let color = rgb(255, 158, 69)
            drawing.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                         with: .radialGradient(Gradient(colors: [color.opacity(opacity), .clear]), center: CGPoint(x: x, y: y),
                                               startRadius: 0, endRadius: radius))
        }

        func shadow(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
            drawing.fill(Path(ellipseIn: CGRect(x: x - width / 2, y: y - 4, width: width, height: 8)), with: .color(.black.opacity(0.32)))
        }

        mutating func paint(showsField: Bool, event: QuestEvent?) {
            let horizon = showsField ? QuestLayout.horizon : size.height
            // The sky starts clear, so the panel's own background carries on from the header.
            func edge(_ step: Int) -> CGFloat { (CGFloat(step) * horizon / 12).rounded() * 2 }
            for step in 0..<6 {
                pixel(0, edge(step), size.width, edge(step + 1) - edge(step), rgb(30, 32, 64).opacity(Double(step) / 5 * 0.95))
            }
            guard showsField else { return }
            for _ in 0..<Int(size.width / 14) {
                pixel(random() * size.width, random() * horizon * 0.8, 2, 2, .white.opacity(0.15 + 0.45 * random()))
            }
            for column in 0...Int(size.width / 2) {
                let x = CGFloat(column) * 2, tall = 10 + 6 * sin(x / 47) + 3 * sin(x / 17)
                pixel(x, horizon - tall, 2, tall, rgb(20, 33, 58))
            }
            castle(size.width - 112, horizon)
            ground(horizon)
            for (x, y, tall) in [(0.02, 50, 34), (0.235, 45, 22), (0.29, 42, 17), (0.6, 42, 18), (0.655, 44, 24), (0.985, 52, 34)]
                as [(CGFloat, CGFloat, CGFloat)] { tree(size.width * x, y, tall) }
            glow(QuestLayout.fire.x, QuestLayout.fire.y - 6, 92, 0.42)
            tent(44, 106)
            if event == .chest { chest(QuestLayout.chest.x, QuestLayout.chest.y) }
            if event == .merchant { merchant(size.width * QuestLayout.merchant.x, QuestLayout.merchant.y) }
            shadow(QuestLayout.fire.x, QuestLayout.fire.y, 30)
        }

        /// Lower than the page ever reaches.
        private static let deepest: CGFloat = 640

        private mutating func ground(_ horizon: CGFloat) {
            let deep = QuestLayout.height - horizon
            // Always as deep, however high the panel is: a random number more or less would move every tuft and
            // flower while the panel changes its height.
            for row in 0..<Int((Self.deepest - horizon) / 2) {
                let y = horizon + CGFloat(row) * 2, near = min(1, (y - horizon) / deep)
                pixel(0, y, size.width, 2, rgb(19 + 14 * near, 43 + 24 * near, 40 + 6 * near))
                // The road widens and bends as it comes near, and runs on below the field.
                let along = (y - horizon) / deep
                let middle = size.width - 85 - (size.width * 0.5) * pow(along, 0.75) + 10 * sin(along * 6), half = 4 + 46 * along
                pixel(middle - half, y, half * 2, 2, rgb(52 + 26 * near, 50 + 18 * near, 50 + 2 * near))
                pixel(middle - half + random() * half * 2, y, 4, 2, rgb(96, 80, 62).opacity(0.7))
                pixel(middle - half - 2, y, 4, 2, rgb(40, 58, 46))
            }
            for _ in 0..<Int(size.width * 0.5) {
                let far = random().squareRoot(), y = horizon + 4 + far * deep
                pixel(random() * size.width, y, 2, far > 0.6 ? 4 : 2, rgb(36 + 24 * far, 76 + 38 * far, 54 + 10 * far))
            }
            for _ in 0..<Int(size.width) {
                pixel(random() * size.width, QuestLayout.height + random() * (Self.deepest - QuestLayout.height), 2, 4, rgb(60, 114, 64))
            }
            for _ in 0..<Int(size.width / 50) {
                let y = horizon + 24 + random() * (deep - 30)
                pixel(random() * size.width, y, 2, 2, [rgb(236, 206, 120), rgb(214, 160, 210), rgb(190, 214, 240)][Int(random() * 2.99)])
            }
        }

        private func castle(_ x: CGFloat, _ ground: CGFloat) {
            let wall = rgb(38, 48, 80), light = rgb(52, 64, 100), lamp = rgb(255, 205, 110)
            pixel(x, ground - 16, 56, 18, wall)
            for (left, tall, wide) in [(-4, 24, 12), (22, 32, 14), (48, 24, 12)] as [(CGFloat, CGFloat, CGFloat)] {
                pixel(x + left, ground - tall, wide, tall + 2, wall)
                pixel(x + left, ground - tall, 2, tall + 2, light)
                for tooth in stride(from: CGFloat(0), to: wide, by: 4) { pixel(x + left + tooth, ground - tall - 2, 2, 2, wall) }
                pixel(x + left + wide / 2 - 1, ground - tall + 8, 2, 4, lamp)
            }
            pixel(x + 26, ground - 8, 6, 10, rgb(20, 24, 44))
        }

        private func tree(_ x: CGFloat, _ y: CGFloat, _ tall: CGFloat) {
            pixel(x - tall / 14, y - tall * 0.2, tall / 7, tall * 0.2, rgb(58, 42, 36))
            for tier in 0..<3 {
                let top = y - tall + CGFloat(tier) * tall * 0.24, deep = tall * 0.34
                for row in 0..<Int(deep / 2) {
                    let half = (CGFloat(row) + 1) * (0.9 + CGFloat(tier) * 0.25)
                    pixel(x - half, top + CGFloat(row) * 2, half * 2, 2, rgb(24, 66, 52))
                    pixel(x - half, top + CGFloat(row) * 2, half * 0.8, 2, rgb(36, 88, 62))
                }
            }
        }

        /// A striped canvas tent seen from its corner: the open front, the long side, poles, pegs and a flag.
        private func tent(_ x: CGFloat, _ ground: CGFloat) {
            let red = rgb(178, 66, 62), redShade = rgb(126, 44, 52), cream = rgb(238, 218, 180), creamShade = rgb(182, 158, 132)
            let wood = rgb(120, 82, 54), tall: CGFloat = 50, half: CGFloat = 32, long: CGFloat = 38
            shadow(x + 14, ground, 112)
            for row in 0..<Int(tall / 2) {
                let down = CGFloat(row) / (tall / 2), y = ground - tall + CGFloat(row) * 2
                // The cloth hangs, so its edge curves outward near the ground.
                let reach = half * (0.25 * down + 0.75 * pow(down, 1.35)) + 2
                // The side, further back and in shade.
                let sideEnd = x + long + reach * 0.62
                if y < ground - 6 {
                    var left = x + reach
                    while left < sideEnd {
                        let stripe = Int((left - x - reach * 0.8) / 9) % 2 == 0
                        pixel(left, y, 2, 2, stripe ? redShade : creamShade)
                        left += 2
                    }
                    pixel(sideEnd - 2, y, 2, 2, rgb(96, 34, 44))
                }
                // The front, striped down from the ridge.
                var left = -reach
                while left < reach {
                    let stripe = Int((abs(left) / max(reach, 1)) * 3.99) % 2 == 0
                    pixel(x + left, y, 2, 2, stripe ? red : cream)
                    left += 2
                }
                // The opening, lit from inside, with its flaps tied back.
                let gap = down > 0.32 ? (down - 0.32) * 25 : 0
                if gap > 1 {
                    pixel(x - gap - 2, y, gap * 2 + 4, 2, creamShade)
                    pixel(x - gap, y, gap * 2, 2, rgb(92 + 60 * down, 50 + 34 * down, 38 + 10 * down))
                    pixel(x - gap, y, 2, 2, rgb(54, 30, 32))
                }
            }
            // The ridge, its beam ends and the scallops under it.
            pixel(x, ground - tall - 2, long + 2, 2, wood)
            pixel(x - 2, ground - tall - 6, 2, 8, wood)
            pixel(x + 2, ground - tall - 6, 2, 6, wood)
            for step in 0..<Int(long / 6) { pixel(x + 6 + CGFloat(step) * 6, ground - tall, 4, 4, step % 2 == 0 ? cream : red) }
            // A flag on the far pole.
            pixel(x + long, ground - tall - 14, 2, 14, wood)
            pixel(x + long + 2, ground - tall - 14, 10, 4, rgb(246, 194, 84))
            pixel(x + long + 2, ground - tall - 10, 6, 2, rgb(206, 148, 58))
            // Ropes and pegs.
            for step in 0..<6 { pixel(x - half - 4 - CGFloat(step), ground - 14 + CGFloat(step) * 2, 2, 2, rgb(150, 132, 104)) }
            pixel(x - half - 10, ground - 2, 4, 4, wood)
            // A lantern at the door and a blanket for whoever sleeps there.
            pixel(x + 18, ground - 18, 2, 4, wood)
            pixel(x + 16, ground - 14, 6, 6, rgb(255, 214, 122))
            glow(x + 19, ground - 11, 18, 0.4)
            pixel(QuestLayout.bed.x - 20, QuestLayout.bed.y - 4, 40, 6, rgb(74, 98, 150))
            pixel(QuestLayout.bed.x - 20, QuestLayout.bed.y - 4, 40, 2, rgb(112, 140, 196))
        }

        private func chest(_ x: CGFloat, _ y: CGFloat) {
            shadow(x, y, 28)
            PixelArt(rows: ["....y..y....", "..yyyyyyyy..", ".bbbbggbbbb.", "bbbbbggbbbbb", "gggggggggggg", "ddddgwwgdddd", "ddddggggdddd", "dddddddddddd"],
                     colors: ["y": rgb(255, 222, 112), "b": rgb(158, 100, 58), "d": rgb(118, 72, 46), "g": rgb(232, 184, 80), "w": rgb(60, 40, 34)])
                .draw(in: drawing, x: x, y: y, unit: 2)
        }

        /// Far up the road, a hooded figure under a pack.
        private func merchant(_ x: CGFloat, _ y: CGFloat) {
            shadow(x, y, 18)
            PixelArt(rows: ["...bbbb....", "..bbbbbb...", "..bggbbhhh.", "..bbbbhhhhh", "..bbbbhhffh", "..bbbbhhffl", "...hhhhhh..", "...hhhhhh..", "...hhhhhh..", "...hh..hh.."],
                     colors: ["b": rgb(150, 106, 66), "g": rgb(232, 184, 80), "h": rgb(94, 78, 142), "f": rgb(240, 210, 176), "l": rgb(120, 82, 54)])
                .draw(in: drawing, x: x, y: y, unit: 1.5)
            glow(x + 7, y - 3, 14, 0.4)
        }
    }
}

/// What moves in the scenery: some stars, and whatever the turn brought along. Each is one small
/// picture over the still scene.
struct QuestScenery: View {
    let width: CGFloat
    let event: QuestEvent?
    let moves: Bool

    /// Where they stand, as a part of the width and points from the top.
    private static let stars: [(CGFloat, CGFloat)] = [(0.075, 14), (0.21, 25), (0.36, 9), (0.49, 22), (0.62, 7), (0.735, 17)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Self.stars.indices, id: \.self) { index in
                MovingSprite(key: index, motion: .twinkle.delayed(by: Double(index) * 0.77), moves: moves) {
                    PixelSprite(art: .star, unit: 1).opacity(index % 2 == 0 ? 0.9 : 0.6)
                }
                .position(x: Self.stars[index].0 * width, y: Self.stars[index].1)
            }
            switch event {
            case .shootingStar:
                MovingSprite(key: 0, motion: .shoot(150), moves: moves) { ShootingStar() }.position(x: width * 0.46 + 28, y: 14)
            case .chest:
                MovingSprite(key: 0, motion: .glint, moves: moves, isEffect: true) { PixelSprite(art: .star, unit: 1.5) }
                    .position(x: QuestLayout.chest.x + 7, y: QuestLayout.chest.y - 14)
            case .merchant:
                MovingSprite(key: 0, motion: .sway, moves: moves) { PixelSprite(art: Self.lantern, unit: 1.5) }
                    .position(x: width * QuestLayout.merchant.x + 7.5, y: QuestLayout.merchant.y - 2.5)
            case nil: EmptyView()
            }
        }
        .frame(width: width, height: QuestLayout.height)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static let lantern = PixelArt(rows: [".l.", ".l.", "yyy", "ywy", "yyy"],
                                          colors: ["l": rgb(120, 82, 54), "y": rgb(255, 214, 122), "w": .white])
}

/// Its head at the lower left and its tail behind it.
private struct ShootingStar: View {
    var body: some View {
        Canvas { drawing, size in
            for step in 0..<14 {
                drawing.fill(Path(CGRect(x: CGFloat(step) * 4, y: size.height - 2 - CGFloat(step), width: 4, height: 2)),
                             with: .color(rgb(255, 244, 200).opacity(1 - Double(step) / 14)), style: FillStyle(antialiased: false))
            }
        }
        .frame(width: 56, height: 16)
    }
}
