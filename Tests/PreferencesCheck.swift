import AppKit

@main
enum PreferencesCheck {
    @MainActor
    static func main() async throws {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func suiteDefaults(_ name: String) -> UserDefaults {
            let defaults = UserDefaults(suiteName: suite + "." + name)!
            defaults.removePersistentDomain(forName: suite + "." + name)
            return defaults
        }
        defer { defaults.removePersistentDomain(forName: suite + ".undo") }

        let languageSettings = NotchController(defaults: defaults)
        precondition(languageSettings.backgroundTheme == .classic)
        for theme in [NotchBackgroundTheme.glass, .wallpaper, .transparent, .snow, .classic] {
            languageSettings.backgroundTheme = theme
            precondition(NotchController(defaults: defaults).backgroundTheme == theme)
        }
        precondition(languageSettings.usageGlowEnabled, "the usage glow starts on")
        languageSettings.usageGlowEnabled = false
        precondition(!NotchController(defaults: defaults).usageGlowEnabled)
        languageSettings.usageGlowEnabled = true
        precondition(languageSettings.usageHistoryEnabled, "the usage history starts on")
        languageSettings.usageHistoryEnabled = false
        precondition(!NotchController(defaults: defaults).usageHistoryEnabled)
        languageSettings.usageHistoryEnabled = true
        defaults.set("unsupported", forKey: "notch.backgroundTheme")
        precondition(NotchController(defaults: defaults).backgroundTheme == .classic)
        precondition(languageSettings.settingsLanguage == .traditionalChinese)
        languageSettings.settingsLanguage = .english
        precondition(NotchController(defaults: defaults).settingsLanguage == .english)
        languageSettings.settingsLanguage = .traditionalChinese
        precondition(NotchController(defaults: defaults).settingsLanguage == .traditionalChinese)
        defaults.set("unsupported", forKey: "notch.settingsLanguage")
        precondition(NotchController(defaults: defaults).settingsLanguage == .traditionalChinese)

        precondition(!NotchController(defaults: defaults).lyricsEnabled)
        precondition(NotchController(defaults: defaults).compactLyricsPlacement == .inNotch)
        let lyricsSettings = NotchController(defaults: defaults)
        lyricsSettings.compactMusicPreview = .lyrics
        lyricsSettings.compactLyricsPlacement = .belowNotch
        let savedLyricsSettings = NotchController(defaults: defaults)
        precondition(savedLyricsSettings.compactLyricsPlacement == .belowNotch)
        precondition(savedLyricsSettings.compactMusicPreview == .lyrics)
        precondition(!savedLyricsSettings.showsLyricsBelowNotch)
        savedLyricsSettings.compactLyricsPlacement = .inNotch
        savedLyricsSettings.compactMusicPreview = .title
        precondition(!NotchController(defaults: defaults).autoHide, "auto-hide is off by default")
        defaults.set("hover", forKey: "notch.trigger")
        defaults.set("smooth", forKey: "notch.motion")
        defaults.set(900, forKey: "notch.widthAdjustment")
        defaults.set(-3, forKey: "notch.thickness")
        defaults.set(9, forKey: "notch.hoverDelay")
        let reopened = NotchController(defaults: defaults)
        precondition(reopened.widthAdjustment == 220)
        precondition(reopened.thickness == 12 && reopened.hoverDelay == 0.8)
        precondition(reopened.trigger == .hover && reopened.motion == .smooth)
        precondition(reopened.playbackTheme == .mint && reopened.lyricTransition == .rise)

        reopened.trigger = .click
        reopened.motion = .off
        reopened.playbackTheme = .rose
        reopened.lyricTransition = .fade
        let savedAppearance = NotchController(defaults: defaults)
        precondition(savedAppearance.playbackTheme == .rose && savedAppearance.lyricTransition == .fade)
        precondition(defaults.string(forKey: "notch.trigger") == "click")
        precondition(defaults.string(forKey: "notch.motion") == "off")

        defaults.set("unknown", forKey: "notch.trigger")
        defaults.set("unknown", forKey: "notch.motion")
        let fallback = NotchController(defaults: defaults)
        precondition(fallback.trigger == .click && fallback.motion == .standard)
        precondition(fallback.selectedTab == .home)
        precondition(fallback.compactContent == .automatic && fallback.compactDiscEnabled &&
                     fallback.compactAgentsEnabled && fallback.compactKeepAwakeEnabled, "every icon left of the bar starts on")
        precondition(fallback.compactDevServers == .standard, "servers count as forgotten after half an hour at first")
        for reminder in DevServerReminder.allCases {
            fallback.compactDevServers = reminder
            let saved = NotchController(defaults: defaults)
            precondition(saved.compactDevServers == reminder && saved.devServers.reminder == reminder, "\(reminder) is saved")
        }
        defaults.set("unknown", forKey: "notch.compactDevServers")
        precondition(NotchController(defaults: defaults).compactDevServers == .standard)
        precondition(fallback.compactMusicPreview == .title)
        defaults.set("lyrics", forKey: "notch.compactMusicPreview")
        precondition(fallback.compactStatusMetrics == [.cpu, .memory, .battery, .thermal])
        fallback.setCompactStatusMetric(.network, enabled: true)
        fallback.setCompactStatusMetric(.cpu, enabled: false)
        fallback.compactContent = .status
        fallback.compactDiscEnabled = false
        fallback.compactAgentsEnabled = false
        fallback.compactKeepAwakeEnabled = false
        precondition(fallback.showsAgentActivity, "the agents page says what they do until it is turned off")
        fallback.showsAgentActivity = false
        let compact = NotchController(defaults: defaults)
        precondition(compact.compactContent == .status && !compact.compactDiscEnabled &&
                     !compact.compactAgentsEnabled && !compact.compactKeepAwakeEnabled && !compact.showsAgentActivity)
        precondition(compact.compactMusicPreview == .lyrics)
        precondition(compact.compactStatusMetrics == [.memory, .battery, .thermal, .network])
        precondition(compact.swapCompactStatusMetrics(.network, .memory))
        precondition(!compact.swapCompactStatusMetrics(.network, .cpu))
        compact.setCompactStatusMetric(.cpu, enabled: true)
        let reordered = NotchController(defaults: defaults)
        precondition(reordered.compactStatusMetrics == [.network, .battery, .thermal, .memory, .cpu])
        reordered.compactContent = .aiUsage
        let aiSummary = NotchController(defaults: defaults)
        precondition(aiSummary.compactContent == .aiUsage && aiSummary.showsStatusSummary)
        precondition(aiSummary.displayedCompactMetrics == [.codex, .claude],
                     "the AI quota summary shows both services")
        precondition(aiSummary.compactStatusMetrics == [.network, .battery, .thermal, .memory, .cpu],
                     "choosing the AI summary keeps the Status metrics for later")
        let statusLayout = CompactStatusLayout(metrics: aiSummary.compactStatusMetrics, cameraWidth: aiSummary.cameraWidth)
        precondition(aiSummary.compactStatusWidth(for: statusLayout) > aiSummary.compactStatusWidth,
                     "the Status page previews its five metrics at their own width, not the AI summary's")
        aiSummary.compactContent = .status
        aiSummary.countdown.setDuration(10 * 60)
        precondition(NotchController(defaults: defaults).countdown.timer == CountdownTimer(duration: 600),
                     "the timer remembers its length")
        aiSummary.countdown.start()
        precondition(aiSummary.showsCompactTimer && aiSummary.compactDiscSpace > 0,
                     "a running countdown sits beside the bar")
        aiSummary.countdown.add(60)
        precondition(NotchController(defaults: defaults).countdown.timer == aiSummary.countdown.timer,
                     "a countdown in progress survives a relaunch")
        aiSummary.countdown.pause()
        precondition(NotchController(defaults: defaults).countdown.timer == aiSummary.countdown.timer, "so does a paused one")
        aiSummary.countdown.reset()
        let moment = Date.now
        let runningTimer = CountdownTimer(duration: 600, state: .running(end: moment + 65))
        let pausedFocus = CountdownTimer(duration: 600, state: .paused(remaining: 65), focus: .first)
        precondition(NotchTimerView.remainingTitle(runningTimer, at: moment, language: .traditionalChinese) == "計時器剩餘 1:05" &&
                     NotchTimerView.remainingTitle(pausedFocus, at: moment, language: .traditionalChinese) == "專注已暫停，剩餘 1:05",
                     "the menu and VoiceOver say what is counting and whether it is paused")
        // Holding −/+: a minute at a time at first, then whole five minutes, always within range.
        precondition(CountdownTimer.adjusted(25 * 60, by: 1, heldFor: 0) == 26 * 60)
        precondition(CountdownTimer.repeatInterval(heldFor: 1) < CountdownTimer.repeatInterval(heldFor: CountdownTimer.fastHold) &&
                     CountdownTimer.repeatInterval(heldFor: CountdownTimer.fastHold) >= 0.25,
                     "five-minute jumps repeat slowly enough to stop on the length wanted")
        precondition(CountdownTimer.adjusted(27 * 60, by: 1, heldFor: CountdownTimer.fastHold) == 30 * 60 &&
                     CountdownTimer.adjusted(30 * 60, by: 1, heldFor: 2) == 35 * 60 &&
                     CountdownTimer.adjusted(27 * 60, by: -1, heldFor: 2) == 25 * 60,
                     "a long hold moves to the next whole five minutes")
        precondition(CountdownTimer.adjusted(98 * 60, by: 1, heldFor: 2) == 99 * 60 &&
                     CountdownTimer.adjusted(4 * 60, by: -1, heldFor: 2) == 60 &&
                     CountdownTimer.adjusted(60, by: -1, heldFor: 0) == 60, "holding stops at either end")
        aiSummary.countdown.adjust(by: 1)
        precondition(aiSummary.countdown.timer == CountdownTimer(duration: 11 * 60), "a click adds exactly one minute")
        aiSummary.countdown.setDuration(600)
        precondition(!aiSummary.showsCompactTimer && aiSummary.countdown.timer.duration == 600,
                     "cancelling returns to the chosen length, not the extended one")
        precondition(!NotchController(defaults: defaults).showsCompactTimer, "a cancelled countdown stays gone")
        let missed = CountdownTimer(duration: 60, state: .running(end: .now - 5)).restored(at: .now)
        precondition(missed.state == .finished, "a countdown that ended while the app was closed shows as finished")
        aiSummary.sounds.set(.none, for: .timer)
        aiSummary.countdown.start(at: .now - 599.8)
        try await Task.sleep(for: .seconds(0.5))
        precondition(aiSummary.countdown.timer.state == .finished && aiSummary.countdown.isAlerting,
                     "a countdown finishes on time and the bell starts pulsing")
        aiSummary.showTimer()
        precondition(aiSummary.countdown.timer.state == .idle && !aiSummary.countdown.isAlerting && aiSummary.selectedTab == .timer,
                     "clicking the bell dismisses it and opens the timer")
        // The dial: a turn is an hour, slow turns add up, and it stops at either end.
        precondition(CountdownTimer.turned(10, by: 90) == 25 && CountdownTimer.turned(10, by: -3) == 9.5,
                     "a quarter turn adds fifteen minutes and half a minute waits for more")
        precondition(CountdownTimer.turned(98, by: 360) == 99 && CountdownTimer.turned(2, by: -360) == 1,
                     "turning stops at 1 and 99 minutes")
        precondition(TimerDial.knobAngle(15 * 60) == 90 && TimerDial.knobAngle(60 * 60) == 0 &&
                     TimerDial.knobAngle(75 * 60) == 90, "the knob sits where the length ends on its lap")
        precondition(TimerDial.minutes(at: 90, from: 10 * 60) == 15 && TimerDial.minutes(at: 90, from: 75 * 60) == 75 &&
                     TimerDial.minutes(at: 1, from: 30 * 60) == 1 && TimerDial.minutes(at: 270, from: 90 * 60) == 99,
                     "a click on the ring sets the length there, on the knob's lap and within 1 to 99 minutes")
        // The Home card switches keeping awake: on for an hour, then off.
        let awake = KeepAwake()
        HomeKeepAwakeCard.toggle(awake)
        guard case .on(let until?) = awake.state else { preconditionFailure("a click on the card keeps the Mac awake") }
        precondition(abs(until.timeIntervalSinceNow - HomeKeepAwakeCard.tapDuration) < 5, "for an hour")
        HomeKeepAwakeCard.toggle(awake)
        precondition(awake.state == .off, "a second click turns it off")
        precondition(HomeLayout.Kind.allCases.contains(.keepAwake) && HomeLayout.Kind.keepAwake.minimumWidth == 1,
                     "the card is offered in the gallery and shrinks to one column")
        // The collapsed badge redraws about once per degree of its slice, on time for each minute,
        // and every second in the last minute.
        precondition(CountdownSchedule.step(for: 25 * 60) == 4 && CountdownSchedule.step(for: 60 * 60) == 10 &&
                     CountdownSchedule.step(for: 5 * 60) == 1, "a step turns the slice about a degree and divides a minute")
        let badgeEnd = Date(timeIntervalSinceReferenceDate: 10_000)
        let redraws = Array(CountdownSchedule(end: badgeEnd, step: 4)
            .entries(from: badgeEnd.addingTimeInterval(-130.5), mode: .normal))
            .map { badgeEnd.timeIntervalSince($0) }
        precondition(redraws.first == 130.5 && redraws[1] == 128 && redraws.contains(120) && redraws.contains(64)
                     && Array(redraws.drop { $0 > 60 }) == stride(from: 60.0, through: 0, by: -1).map { $0 },
                     "the badge redraws every 4 seconds to the last minute, then every second to the end")
        precondition(Array(CountdownSchedule(end: nil, step: 4).entries(from: badgeEnd, mode: .normal)) == [badgeEnd],
                     "a paused badge draws once")
        // Focus sessions: focus, short break, and a long break after the fourth focus.
        var round = FocusRound.first
        var kinds: [FocusRound.Kind] = []
        for _ in 0..<9 { kinds.append(round.kind); round = round.next }
        precondition(kinds == [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak, .focus]
                     && round == FocusRound(kind: .shortBreak, round: 1),
                     "four focuses with short breaks, a long break, then the cycle starts over")
        let focus = aiSummary.countdown
        focus.setMode(.focus)
        precondition(focus.timer == CountdownTimer(duration: TimerModel.defaultFocusLength, focus: .first),
                     "focus mode starts from a 25-minute focus")
        focus.setDuration(30 * 60)
        precondition(NotchController(defaults: defaults).countdown.timer == CountdownTimer(duration: 30 * 60, focus: .first)
                     && NotchController(defaults: defaults).countdown.mode == .focus,
                     "focus mode and its length survive a relaunch")
        focus.start(at: .now - 30 * 60 + 0.2)
        try await Task.sleep(for: .seconds(0.5))
        precondition(focus.timer.state == .finished && focus.timer.focus == .first, "a focus finishes like a countdown")
        aiSummary.showTimer()
        precondition(focus.timer.state == .finished, "opening the timer keeps a finished focus, so the break can start")
        focus.advance()
        precondition(focus.timer.isRunning && focus.timer.duration == TimerModel.shortBreakLength
                     && focus.timer.focus == FocusRound(kind: .shortBreak, round: 1), "the break follows the focus")
        precondition(NotchController(defaults: defaults).countdown.timer == focus.timer, "a break in progress survives a relaunch")
        focus.advance()
        precondition(focus.timer.isRunning && focus.timer.duration == 30 * 60 && focus.timer.focus?.round == 2,
                     "skipping the break starts the next focus at the chosen length")
        focus.reset()
        precondition(focus.timer == CountdownTimer(duration: 30 * 60, focus: .first), "ending goes back to the first focus")
        focus.setMode(.timer)
        precondition(focus.timer == CountdownTimer(duration: 600) && !aiSummary.showsCompactTimer,
                     "the plain timer keeps its own length")
        aiSummary.sounds.set(.glass, for: .timer)
        precondition(aiSummary.sounds.sound(for: .approval) == .ping && aiSummary.sounds.sound(for: .timer) == .glass)
        aiSummary.sounds.set(.none, for: .reply)
        precondition(NotchController(defaults: defaults).sounds.sound(for: .reply) == .none, "a muted event stays muted")
        aiSummary.sounds.isEnabled = false
        precondition(!NotchController(defaults: defaults).sounds.isEnabled, "the quick mute persists")
        aiSummary.sounds.isEnabled = true
        precondition(AlertSound.allCases.allSatisfy { $0.systemName.map { NSSound(named: $0) != nil } ?? true },
                     "every sound choice is a macOS system sound")
        var allStatusCards = HomeLayout(cards: [])
        for kind in HomeLayout.Kind.allCases {
            allStatusCards.add(kind)
        }
        precondition(allStatusCards.cards.count == HomeLayout.Kind.allCases.count)
        precondition(allStatusCards.cards.contains { $0.kind == .disk })
        precondition(allStatusCards.cards.contains { $0.kind == .network })
        precondition(HomeLayout.Card(kind: .cpu, width: 1).fitsGrid && HomeLayout.Card(kind: .timer, width: 1).fitsGrid,
                     "a card with a short reading fits in one column")
        precondition(!HomeLayout.Card(kind: .disk, width: 1).fitsGrid && !HomeLayout.Card(kind: .network, width: 1).fitsGrid,
                     "disk space and network rates keep two columns")
        var oneColumn = HomeLayout(cards: [HomeLayout.Card(kind: .cpu, width: 1)])
        oneColumn.add(.memory)
        precondition(oneColumn.cards.map(\.width) == [1, HomeLayout.defaultWidth] && oneColumn.cards[1].column == 1,
                     "a one-column card is kept, and a new card starts at the default width beside it")
        let savedDashboard = try! JSONEncoder().encode(allStatusCards)
        precondition(try! JSONDecoder().decode(HomeLayout.self, from: savedDashboard) == allStatusCards)
        let priorCodexLayout = Data(#"{"cards":[{"kind":"codex","column":0,"row":2,"width":6,"height":1},{"kind":"cpu","column":0,"row":1,"width":3,"height":1}]}"#.utf8)
        precondition(try! JSONDecoder().decode(HomeLayout.self, from: priorCodexLayout).cards == [
            HomeLayout.Card(kind: .codex, row: 2, width: 6),
            HomeLayout.Card(kind: .cpu, row: 1, width: 3)
        ])
        precondition(allStatusCards.cards.contains { $0.kind == .codex })
        let futureKindLayout = Data(#"{"cards":[{"kind":"weather","column":0,"row":0,"width":6,"height":1},{"kind":"cpu","column":0,"row":1,"width":3,"height":1}]}"#.utf8)
        precondition(try! JSONDecoder().decode(HomeLayout.self, from: futureKindLayout).cards == [
            HomeLayout.Card(kind: .cpu, row: 1, width: 3)
        ])
        var lowered = HomeLayout(cards: [HomeLayout.Card(kind: .cpu, row: 2, width: 3),
                                         HomeLayout.Card(kind: .memory, column: 3, row: 3, width: 3)])
        lowered.removeLeadingEmptyRows()
        precondition(lowered.cards.map(\.row) == [0, 1] && lowered.occupiedRows == 2)
        var dropped = HomeLayout()
        precondition(dropped.insert(.codex, column: 3, row: 1))
        precondition(dropped.cards.contains(HomeLayout.Card(kind: .codex, column: 3, row: 1)))
        precondition(dropped.cards.count == 4 && !dropped.insert(.codex, column: 0, row: 0))
        precondition(Set(dropped.cards.indices.flatMap { a in dropped.cards.indices.filter { $0 > a }.map { (a, $0) } }
            .map { dropped.cards[$0.0].overlaps(dropped.cards[$0.1]) }) == [false])
        precondition(fallback.codexRefreshMinutes == 5)
        fallback.codexRefreshMinutes = 10
        precondition(NotchController(defaults: defaults).codexRefreshMinutes == 10)
        precondition(fallback.noticeSize == 24 && fallback.noticeStyle == .glass)
        precondition(fallback.homeShowsCodex && fallback.homeShowsClaude)
        fallback.homeShowsClaude = false
        precondition(!NotchController(defaults: defaults).homeShowsClaude)
        fallback.homeShowsClaude = true
        let petDirectory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: petDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: petDirectory) }
        fallback.reloadPets(from: petDirectory)
        precondition(fallback.selectedPet?.id == "snowSparrow" && fallback.petEnabled && !fallback.automaticNoticeBanner)
        // New built-in pets may join; the two the guide names stay, in file name order.
        let bundledPets = fallback.petCatalog.pets.map(\.id)
        precondition(Set(bundledPets).isSuperset(of: ["snowSparrow", "waddlePenguin"]) && bundledPets == bundledPets.sorted())
        precondition(fallback.selectedPet?.size == 20 && fallback.selectedPet?.motion(.run)?.frames.count == 4)
        precondition(fallback.selectedPet?.motion(.poke)?.frames.count == 8)
        precondition(fallback.selectedPet?.motion(.poke)?.interval(for: .poke) == 0.12)
        // Every built-in pet has every motion. Its drawn area sets its scale, so a motion reaching
        // further would shrink the pet in all of them; these are the areas from before idle and cheer.
        let areas = ["borderCollie": CGRect(x: 0, y: 0, width: 20, height: 19), "samoyed": CGRect(x: 0, y: 0, width: 20, height: 19),
                     "campFox": CGRect(x: 0, y: 3, width: 20, height: 16), "chubbyCat": CGRect(x: 0, y: 0, width: 20, height: 20),
                     "floppyDog": CGRect(x: 0, y: 0, width: 20, height: 19),
                     "calicoCat": CGRect(x: 0, y: 0, width: 20, height: 20), "tabbyCat": CGRect(x: 0, y: 0, width: 20, height: 20),
                     "tuxedoCat": CGRect(x: 0, y: 0, width: 20, height: 20),
                     "meadowRabbit": CGRect(x: 1, y: 0, width: 19, height: 19), "napBear": CGRect(x: 1, y: 0, width: 19, height: 19),
                     "nightOwl": CGRect(x: 1, y: 0, width: 19, height: 19), "pondFrog": CGRect(x: 0, y: 3, width: 20, height: 16),
                     "roundHedgehog": CGRect(x: 2, y: 1, width: 18, height: 18), "snowSparrow": CGRect(x: 0, y: 0, width: 20, height: 19),
                     "waddlePenguin": CGRect(x: 0, y: 0, width: 20, height: 19)]
        for pet in fallback.petCatalog.pets {
            precondition(pet.poses == NotchPetPose.allCases, "\(pet.id) has \(pet.poses)")
            if let area = areas[pet.id] {
                precondition(pet.artworkBounds == area, "\(pet.id) now fills \(pet.artworkBounds), so its size changes")
            }
        }
        precondition(fallback.selectedPet?.motion(.idle)?.interval(for: .idle) == 0.32)
        fallback.selectedPetID = "dog"
        fallback.petEnabled = false
        fallback.automaticNoticeBanner = true
        let petSettings = NotchController(defaults: defaults)
        petSettings.reloadPets(from: petDirectory)
        precondition(petSettings.selectedPet?.id == "snowSparrow" && petSettings.selectedPetID == "dog" &&
                     !petSettings.petEnabled && petSettings.automaticNoticeBanner)
        // Every built-in animal is coloured in every motion and keeps the outline it has without colours.
        for pet in fallback.petCatalog.pets where QuestAnimal.all.contains(pet.id) {
            for pose in pet.poses {
                let motion = pet.motion(pose)!
                precondition(motion.colors != nil, "\(pet.id) has colours for \(pose)")
                for (frame, colors) in zip(motion.frames, motion.colors!) {
                    precondition(zip(frame.joined(), colors.joined()).allSatisfy { $0 != "#" || $1 != "." }, "\(pet.id) \(pose)")
                }
            }
        }
        // Even pixels when the pet keeps its size; on a coarse display a small one stays as it was.
        precondition(PetPlacement.evenUnit(2.1, scale: 2) == 2 && PetPlacement.evenUnit(1.4, scale: 2) == 1.5 &&
                     PetPlacement.evenUnit(1.3, scale: 1) == 1.3)

        // Adding a pet copies it in as <id>.json, replaces an older copy, and switches to it.
        let addDirectory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: addDirectory) }
        let sparrowJSON = try String(contentsOfFile: "Resources/Pets/snowSparrow.json", encoding: .utf8)
        let picked = addDirectory.appending(path: "picked")
        try FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let custom = picked.appending(path: "my pet.json")
        try sparrowJSON.replacingOccurrences(of: "\"snowSparrow\"", with: "\"customFinch\"")
            .write(to: custom, atomically: true, encoding: .utf8)
        let pets = addDirectory.appending(path: "pets")
        try FileManager.default.createDirectory(at: pets, withIntermediateDirectories: true)
        try sparrowJSON.replacingOccurrences(of: "\"snowSparrow\"", with: "\"customFinch\"")
            .write(to: pets.appending(path: "old-name.json"), atomically: true, encoding: .utf8)
        petSettings.petEnabled = false
        let added = try petSettings.installPet(from: custom, into: pets)
        precondition(added.id == "customFinch" && petSettings.selectedPet?.id == "customFinch" && petSettings.petEnabled)
        precondition(FileManager.default.fileExists(atPath: pets.appending(path: "customFinch.json").path) &&
                     !FileManager.default.fileExists(atPath: pets.appending(path: "old-name.json").path),
                     "an older copy of the same pet is replaced")
        do {
            try NotchPetCatalog.install(URL(fileURLWithPath: "Resources/Pets/snowSparrow.json"), into: pets)
            preconditionFailure("a built-in pet's id is refused")
        } catch {
            precondition(error as? NotchPetProblem == .duplicateID)
        }
        let broken = picked.appending(path: "broken.json")
        try "{}".write(to: broken, atomically: true, encoding: .utf8)
        do {
            try NotchPetCatalog.install(broken, into: pets)
            preconditionFailure("a broken file is refused")
        } catch {
            precondition(error as? NotchPetProblem == .unreadable)
        }
        precondition(!FileManager.default.fileExists(atPath: pets.appending(path: "broken.json").path))

        // The pet guide tells people to copy the built-in snow sparrow, so check that path end to end.
        let sparrow = try String(contentsOfFile: "Resources/Pets/snowSparrow.json", encoding: .utf8)
        let example = sparrow.replacingOccurrences(of: #""id": "snowSparrow""#, with: #""id": "my-sparrow""#)
            .replacingOccurrences(of: #""name": "雪雀""#, with: #""name": "我的雪雀""#)
        // Drop the optional motions, which come last, to cover a file from before there were any.
        let pokeStart = example.range(of: ",\n    \"poke\": {")!
        let customExample = String(example[..<pokeStart.lowerBound]) + "\n  }\n}\n"
        let customPet = petDirectory.appending(path: "custom.json")
        try customExample.write(to: customPet, atomically: true, encoding: .utf8)
        try sparrow.write(to: petDirectory.appending(path: "duplicate.json"), atomically: true, encoding: .utf8)
        try example.replacingOccurrences(of: #""size": 20"#, with: #""size": 8"#)
            .write(to: petDirectory.appending(path: "invalid-grid.json"), atomically: true, encoding: .utf8)
        petSettings.reloadPets(from: petDirectory)
        precondition(petSettings.petCatalog.rejectedFiles == ["duplicate.json", "invalid-grid.json"])
        precondition(petSettings.petCatalog.problems == ["duplicate.json": .duplicateID,
                                                         "invalid-grid.json": .grid("sleep", 8)])
        precondition(petSettings.petsReloadedAt != nil)
        try example.replacingOccurrences(of: "my-sparrow", with: "fast-sparrow")
            .replacingOccurrences(of: #""label": "閉眼縮身睡覺""#, with: #""label": "閉眼縮身睡覺", "frameMilliseconds": 65"#)
            .write(to: petDirectory.appending(path: "too-fast.json"), atomically: true, encoding: .utf8)
        petSettings.reloadPets(from: petDirectory)
        precondition(petSettings.petCatalog.problems["too-fast.json"] == .frameInterval("sleep", 65))
        precondition(NotchPetProblem.frameInterval("run", 65).message(in: .english)
                     == "The run motion's frameMilliseconds must be 80 to 2000 (now 65)")
        try FileManager.default.removeItem(at: petDirectory.appending(path: "too-fast.json"))
        // The four other motions are still required.
        let walkless = customExample.replacingOccurrences(of: "my-sparrow", with: "walkless")
        let walk = walkless.range(of: "    \"walk\": {")!.lowerBound..<walkless.range(of: "    \"run\": {")!.lowerBound
        try walkless.replacingCharacters(in: walk, with: "")
            .write(to: petDirectory.appending(path: "walkless.json"), atomically: true, encoding: .utf8)
        petSettings.reloadPets(from: petDirectory)
        precondition(petSettings.petCatalog.problems["walkless.json"] == .missingMotion("walk"))
        try FileManager.default.removeItem(at: petDirectory.appending(path: "walkless.json"))
        for (name, change, problem) in [("bad-palette", ("#F4F7FD", "white"), NotchPetProblem.palette),
                                        ("bad-colors", ("\"w\": \"#F4F7FD\"", "\"q\": \"#F4F7FD\""), .colors("sleep"))] {
            let file = petDirectory.appending(path: name + ".json")
            let text = example.replacingOccurrences(of: "my-sparrow", with: name).replacingOccurrences(of: change.0, with: change.1)
            try text.write(to: file, atomically: true, encoding: .utf8)
            petSettings.reloadPets(from: petDirectory)
            precondition(petSettings.petCatalog.problems[name + ".json"] == problem, name)
            try FileManager.default.removeItem(at: file)
        }
        petSettings.selectedPetID = "my-sparrow"
        precondition(petSettings.selectedPet?.name == "我的雪雀")
        precondition(petSettings.selectedPet?.motion(.walk)?.frames.count == 4)
        precondition(petSettings.selectedPet?.poses == [.sleep, .walk, .run, .mail])
        try FileManager.default.removeItem(at: customPet)
        petSettings.reloadPets(from: petDirectory)
        precondition(petSettings.selectedPet?.id == "snowSparrow" && petSettings.selectedPetID == "my-sparrow")
        try customExample.write(to: customPet, atomically: true, encoding: .utf8)
        let reopenedPet = NotchController(defaults: defaults)
        reopenedPet.reloadPets(from: petDirectory)
        precondition(reopenedPet.selectedPet?.id == "my-sparrow")
        fallback.noticeSize = 27
        fallback.noticeStyle = .fade
        let savedNoticeAppearance = NotchController(defaults: defaults)
        precondition(savedNoticeAppearance.noticeSize == 27 && savedNoticeAppearance.noticeStyle == .fade)
        for style in [NoticeStyle.slide, .spring] {
            fallback.noticeStyle = style
            precondition(NotchController(defaults: defaults).noticeStyle == style)
        }
        defaults.set(18, forKey: "notifications.size")
        precondition(NotchController(defaults: defaults).noticeSize == 20)
        precondition(fallback.homeLayout.occupiedRows == 2)
        fallback.homeLayout.add(.battery)
        fallback.homeLayout.add(.battery)
        fallback.homeLayout.remove(.music)
        let battery = HomeLayout.Card(kind: .battery, column: 1, row: 1, width: 4, height: 2)
        precondition(fallback.homeLayout.place(battery))
        let cards = fallback.homeLayout.cards
        precondition(cards.count == 3)
        precondition(cards.allSatisfy { card in
            card.fitsGrid && !cards.contains { $0.kind != card.kind && $0.overlaps(card) }
        })
        precondition(!fallback.homeLayout.place(HomeLayout.Card(kind: .battery, column: 5, width: 4)))
        let undoing = NotchController(defaults: suiteDefaults("undo"))
        let original = undoing.homeLayout
        undoing.isEditingHome = true
        undoing.homeLayout.remove(.music)
        undoing.homeLayout.add(.battery)
        precondition(undoing.homeLayoutUndoStack.count == 2)
        undoing.undoHomeLayoutChange()
        precondition(!undoing.homeLayout.cards.contains { $0.kind == .battery } && undoing.homeLayoutUndoStack.count == 1)
        undoing.undoHomeLayoutChange()
        undoing.undoHomeLayoutChange()
        precondition(undoing.homeLayout == original && undoing.homeLayoutUndoStack.isEmpty,
                     "undo steps back through every change and stops at the layout editing began with")
        undoing.homeLayout.remove(.cpu)
        undoing.isEditingHome = false
        precondition(undoing.homeLayoutUndoStack.isEmpty, "the undo history ends with the editing session")
        undoing.homeLayout.remove(.memory)
        precondition(undoing.homeLayoutUndoStack.isEmpty, "changes outside editing are not recorded")
        let savedHome = NotchController(defaults: defaults).homeLayout
        precondition(savedHome.cards == cards && savedHome.cards.last == battery)
        for kind in HomeLayout.Kind.allCases { fallback.homeLayout.remove(kind) }
        precondition(NotchController(defaults: defaults).homeLayout.cards.isEmpty)
        defaults.set(Data(#"{"cards":[{"kind":"unknown"}]}"#.utf8), forKey: "notch.homeLayout")
        precondition(NotchController(defaults: defaults).homeLayout == HomeLayout(),
                     "a layout with no readable card falls back to the default")
        precondition(fallback.pinnedApps == [.music, .status])
        fallback.togglePinnedApp(.aiUsage)
        precondition(NotchController(defaults: defaults).pinnedApps.contains(.aiUsage))
        fallback.togglePinnedApp(.aiUsage)
        fallback.togglePinnedApp(.music)
        fallback.togglePinnedApp(.appManager)
        let shortcuts = NotchController(defaults: defaults)
        precondition(shortcuts.pinnedApps == [.status])
        shortcuts.togglePinnedApp(.status)
        precondition(NotchController(defaults: defaults).pinnedApps.isEmpty)
        // Status and AI Usage took Chinese names; pins saved under the old names still load.
        defaults.set(["Status", "AI Usage"], forKey: "notch.pinnedApps")
        let renamed = NotchController(defaults: defaults)
        precondition(renamed.pinnedApps == [.status, .aiUsage], "pins saved before the rename are kept")
        precondition(NotchTab.status.title == "系統狀態" && NotchTab.aiUsage.title == "AI 額度" &&
                     SettingsLanguage.english.text(NotchTab.status.title) == "Status" &&
                     SettingsLanguage.english.text(NotchTab.aiUsage.title) == "AI Usage",
                     "the tabs read in Chinese and keep their English names")
        precondition(SettingsCategory.status.title == NotchTab.status.title &&
                     SettingsCategory.allCases.firstIndex(of: .calendar) == SettingsCategory.allCases.firstIndex(of: .aiUsage)! + 1,
                     "Settings names its pages like the tabs, with Calendar after AI Usage")
        precondition(renamed.meetingReminderEnabled, "the meeting reminder starts on")
        renamed.meetingReminderEnabled = false
        precondition(!NotchController(defaults: defaults).meetingReminderEnabled, "turning the reminder off persists")
        precondition(renamed.calendarModel.hiddenCalendars.isEmpty, "every calendar starts shown")
        renamed.calendarModel.showSample(CalendarAgenda())
        renamed.calendarModel.setCalendar("work", shown: false)
        renamed.calendarModel.setCalendar("team", shown: false)
        renamed.calendarModel.setCalendar("work", shown: true)
        precondition(NotchController(defaults: defaults).calendarModel.hiddenCalendars == ["team"],
                     "only the calendars turned off stay hidden")

        // Nothing samples, asks or animates for a panel no one can see.
        let watched = NotchController(defaults: defaults)
        watched.motion = .off
        watched.selectedTab = .status
        watched.compactContent = .status
        let away = NSPoint(x: -10_000, y: -10_000)
        watched.autoHide = true
        watched.updateAutoHide(pointer: away, immediate: true)
        try await Task.sleep(for: .milliseconds(200))
        precondition(watched.isTucked && !watched.isPanelInSight && watched.systemStatus.snapshot == nil &&
                     watched.visibleCodexRefreshInterval == nil, "a tucked bar stops sampling")
        watched.autoHide = false
        precondition(!watched.isTucked && watched.systemStatus.snapshot != nil &&
                     watched.visibleCodexRefreshInterval == watched.codexRefreshMinutes, "coming back samples at once")
        watched.workspaceVisibilityChanged(Notification(name: NotchController.screenLocked))
        precondition(watched.systemStatus.snapshot == nil && watched.visibleCodexRefreshInterval == nil,
                     "a locked screen stops sampling and asking for the quota, on the pages too")
        watched.workspaceVisibilityChanged(Notification(name: NotchController.screenUnlocked))
        precondition(watched.systemStatus.snapshot != nil && watched.visibleCodexRefreshInterval != nil)

        // The music bar cannot be thinner than its text, or than the camera beside it.
        let beside = CompactMusicLayout(cameraInset: 38, besideCamera: true)
        let below = CompactMusicLayout(cameraInset: 38, besideCamera: false)
        let external = CompactMusicLayout(cameraInset: 0, besideCamera: false)
        precondition(beside.minimumThickness == 38 && below.minimumThickness == 34 && external.minimumThickness == 34)
        precondition(CompactMusicLayout(cameraInset: 32, besideCamera: true).minimumThickness == 34)
        for bar in [beside, below, external] {
            let steps = (Int(bar.minimumThickness)...72).map { bar.height(CGFloat($0)) }
            precondition(zip(steps, steps.dropFirst()).allSatisfy { $1 == $0 + 1 }, "every step of the slider changes the bar")
            precondition(bar.height(12) == steps[0], "and it starts at the thinnest bar drawn")
        }
        precondition(beside.height(50) == 50 && below.height(50) == 88 && external.height(50) == 50)

        let sizes = NotchController(defaults: suiteDefaults("sizes"))
        defer { defaults.removePersistentDomain(forName: suite + ".sizes") }
        sizes.compactContent = .music
        precondition(sizes.thickness == 28 && sizes.musicThickness == 34 && sizes.musicSizeIsDefault,
                     "the default reads as the thickness drawn")
        sizes.thickness = 20
        sizes.musicThickness = 34
        sizes.resetMusicSize()
        precondition(sizes.thickness == 20 && sizes.musicSizeIsDefault, "the empty bar's own thickness is kept until the slider moves")
        sizes.musicThickness = 40
        precondition(sizes.thickness == 40 && sizes.musicThickness == 40 && !sizes.musicSizeIsDefault)
        sizes.resetMusicSize()
        precondition(sizes.thickness == 28 && sizes.musicSizeIsDefault)

        // A panel that is never shown has the real screen's size and name.
        if NSScreen.screens.first != nil {
            NSApplication.shared.setActivationPolicy(.prohibited)
            sizes.motion = .off
            sizes.hidesInFullScreen = false
            sizes.menuBarIcons.read = { [] }
            sizes.panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: true)
            sizes.compactContent = .status
            guard let name = sizes.activeDisplayName else { preconditionFailure("the panel knows its screen") }
            precondition(sizes.automaticDisplayTitle == "自動（\(name)）")
            sizes.preferredDisplayID = "chosen"
            precondition(sizes.activeDisplayName != nil && sizes.automaticDisplayTitle == "自動",
                         "Automatic does not claim a screen someone chose")
            sizes.preferredDisplayID = nil
            precondition(sizes.automaticDisplayTitle == "自動（\(name)）")

            precondition(sizes.displayedCompactMetrics.count > 2)
            sizes.hoverDelay = NotchController.hoverDelayRange.lowerBound
            sizes.hoverChanged(true)
            try await Task.sleep(for: .milliseconds(500))
            precondition(!sizes.isExpanded && sizes.showsSupplementalStatus == (sizes.cameraWidth > 0),
                         "with a click to open, hovering only adds the row below the camera")
            sizes.hoverChanged(false)
            sizes.trigger = .hover
            sizes.hoverChanged(true)
            try await Task.sleep(for: .milliseconds(500))
            precondition(sizes.isExpanded && !sizes.showsSupplementalStatus, "set to hover, hovering opens the panel")
            sizes.toggle()
            if sizes.cameraWidth == 0 { print("SKIP hovering beside a camera: this display has none") }
        }
        print("PASS preference bounds, persistence, and fallback")
    }
}
