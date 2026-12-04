import Foundation

@main
enum PreferencesCheck {
    @MainActor
    static func main() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        precondition(!NotchController(defaults: defaults).lyricsEnabled)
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
        defaults.removeObject(forKey: "notch.systemLyricsEnabled")
        defaults.set(true, forKey: "notch.lyricsEnabled")
        defaults.set(false, forKey: "notch.browserLyricsEnabled")
        precondition(!NotchController(defaults: defaults).lyricsEnabled)
        precondition(defaults.object(forKey: "notch.systemLyricsEnabled") as? Bool == false)
        precondition(defaults.object(forKey: "notch.browserLyricsEnabled") == nil)
        print("PASS preference migration, precedence, bounds, persistence, and fallback")
    }
}
