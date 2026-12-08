import Foundation

@main
enum PreferencesCheck {
    @MainActor
    static func main() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let languageSettings = NotchController(defaults: defaults)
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
        defaults.set("寬", forKey: "notch.width")
        defaults.set("滑鼠停留", forKey: "notch.trigger")
        defaults.set("平穩", forKey: "notch.motion")
        defaults.set(true, forKey: "notch.lyricsEnabled")
        let migrated = NotchController(defaults: defaults)
        precondition(migrated.playbackTheme == .mint && migrated.lyricTransition == .rise)
        precondition(migrated.widthAdjustment == 44)
        precondition(migrated.trigger == .hover && migrated.motion == .smooth)
        precondition(migrated.lyricsEnabled && defaults.bool(forKey: "notch.systemLyricsEnabled"))
        precondition(defaults.object(forKey: "notch.lyricsEnabled") == nil)
        precondition(defaults.object(forKey: "notch.widthAdjustment") as? Double == 44)
        precondition(defaults.object(forKey: "notch.width") == nil)
        precondition(defaults.string(forKey: "notch.trigger") == "hover")
        precondition(defaults.string(forKey: "notch.motion") == "smooth")

        defaults.set("窄", forKey: "notch.width")
        defaults.set(900, forKey: "notch.widthAdjustment")
        defaults.set(-3, forKey: "notch.thickness")
        defaults.set(9, forKey: "notch.hoverDelay")
        let reopened = NotchController(defaults: defaults)
        precondition(reopened.widthAdjustment == 220)
        precondition(reopened.thickness == 12 && reopened.hoverDelay == 0.8)
        precondition(reopened.trigger == .hover && reopened.motion == .smooth)
        precondition(defaults.object(forKey: "notch.width") == nil)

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
        precondition(fallback.compactContent == .automatic && fallback.compactDiscEnabled)
        precondition(fallback.compactMusicPreview == .title)
        defaults.set("lyrics", forKey: "notch.compactContent")
        let musicPreview = NotchController(defaults: defaults)
        precondition(musicPreview.compactContent == .music && musicPreview.compactMusicPreview == .lyrics)
        precondition(defaults.string(forKey: "notch.compactContent") == "music")
        defaults.set("memory", forKey: "notch.compactContent")
        let statusPreview = NotchController(defaults: defaults)
        precondition(statusPreview.compactContent == .status && statusPreview.compactStatusMetrics == [.memory])
        precondition(fallback.compactStatusMetrics == [.cpu, .memory, .battery, .thermal])
        fallback.setCompactStatusMetric(.network, enabled: true)
        fallback.setCompactStatusMetric(.cpu, enabled: false)
        fallback.compactContent = .status
        fallback.compactDiscEnabled = false
        let compact = NotchController(defaults: defaults)
        precondition(compact.compactContent == .status && !compact.compactDiscEnabled)
        precondition(compact.compactMusicPreview == .lyrics)
        precondition(compact.compactStatusMetrics == [.memory, .battery, .thermal, .network])
        precondition(compact.swapCompactStatusMetrics(.network, .memory))
        precondition(!compact.swapCompactStatusMetrics(.network, .cpu))
        compact.setCompactStatusMetric(.cpu, enabled: true)
        let reordered = NotchController(defaults: defaults)
        precondition(reordered.compactStatusMetrics == [.network, .battery, .thermal, .memory, .cpu])
        var allStatusCards = HomeLayout(cards: [])
        for kind in HomeLayout.Kind.allCases {
            allStatusCards.add(kind)
        }
        precondition(allStatusCards.cards.count == 7)
        precondition(allStatusCards.cards.contains { $0.kind == .disk })
        precondition(allStatusCards.cards.contains { $0.kind == .network })
        let savedDashboard = try! JSONEncoder().encode(allStatusCards)
        precondition(try! JSONDecoder().decode(HomeLayout.self, from: savedDashboard) == allStatusCards)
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
        let savedHome = NotchController(defaults: defaults).homeLayout
        precondition(savedHome.cards == cards && savedHome.cards.last == battery)
        for kind in HomeLayout.Kind.allCases { fallback.homeLayout.remove(kind) }
        precondition(NotchController(defaults: defaults).homeLayout.cards.isEmpty)
        let legacy = Data(#"{"cards":[{"kind":"cpu","isWide":false},{"kind":"battery","isWide":false},{"kind":"music","isWide":true}]}"#.utf8)
        defaults.set(legacy, forKey: "notch.homeLayout")
        precondition(NotchController(defaults: defaults).homeLayout.cards == [
            HomeLayout.Card(kind: .cpu, width: 3),
            HomeLayout.Card(kind: .battery, column: 3, width: 3),
            HomeLayout.Card(kind: .music, row: 1, width: 6)
        ])
        precondition(fallback.pinnedApps == [.music, .status])
        fallback.togglePinnedApp(.music)
        fallback.togglePinnedApp(.appManager)
        let shortcuts = NotchController(defaults: defaults)
        precondition(shortcuts.pinnedApps == [.status])
        shortcuts.togglePinnedApp(.status)
        precondition(NotchController(defaults: defaults).pinnedApps.isEmpty)
        defaults.removeObject(forKey: "notch.systemLyricsEnabled")
        defaults.set(true, forKey: "notch.lyricsEnabled")
        defaults.set(false, forKey: "notch.browserLyricsEnabled")
        precondition(!NotchController(defaults: defaults).lyricsEnabled)
        precondition(defaults.object(forKey: "notch.systemLyricsEnabled") as? Bool == false)
        precondition(defaults.object(forKey: "notch.browserLyricsEnabled") == nil)
        print("PASS preference migration, precedence, bounds, persistence, and fallback")
    }
}
