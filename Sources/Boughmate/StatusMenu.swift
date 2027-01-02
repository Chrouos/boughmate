import AppKit

/// The menu bar icon and its menu. The items follow the panel, the timer, Keep Awake and Settings,
/// so they are made again each time the menu opens.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let controller: NotchController

    init(controller: NotchController) {
        self.controller = controller
        super.init()
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                     accessibilityDescription: "Boughmate")
        item.button?.toolTip = "Boughmate"
        let menu = NSMenu()
        menu.delegate = self
        menuNeedsUpdate(menu)
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let language = controller.settingsLanguage
        menu.removeAllItems()
        menu.addItem(ActionItem(language.text(controller.isExpanded ? "收合面板" : "展開面板")) { [unowned controller] in controller.toggle() })
        let timer = menu.addItem(withTitle: language.text("計時器"), action: nil, keyEquivalent: "")
        timer.submenu = timerMenu(controller.countdown, language: language)
        let keepAwake = menu.addItem(withTitle: language.text("保持喚醒"), action: nil, keyEquivalent: "")
        keepAwake.submenu = keepAwakeMenu(controller.keepAwake, language: language)
        keepAwake.state = controller.keepAwake.isOn ? .on : .off
        // The arrow can be behind the notch itself when the menu bar is full.
        let tuck = controller.menuBarTuck
        if tuck.state != .off {
            menu.addItem(ActionItem(language.text(tuck.state == .tucked ? "顯示收起的圖示" : "收起選單列圖示"), run: tuck.click))
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem(language.text("打開 Boughmate")) { [unowned controller] in controller.showReport() })
        menu.addItem(ActionItem(language.text("設定⋯"), key: ",") { [unowned controller] in controller.showSettings() })
        menu.addItem(ActionItem(language.text("同步歌詞（LRCLIB）"), isOn: controller.lyricsEnabled) { [unowned controller] in
            controller.lyricsEnabled.toggle()
        })
        // Sounds can be switched off in one click, without opening Settings.
        menu.addItem(ActionItem(language.text("提示音"), isOn: controller.sounds.isEnabled) { [unowned controller] in
            controller.sounds.isEnabled.toggle()
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem(language.text("結束 Boughmate"), key: "q") { NSApp.terminate(nil) })
    }

    private func keepAwakeMenu(_ keepAwake: KeepAwake, language: SettingsLanguage) -> NSMenu {
        let menu = NSMenu()
        if let status = keepAwake.status(language: language) {
            menu.addItem(withTitle: status, action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(ActionItem(language.text("關閉")) { keepAwake.turnOff() })
            menu.addItem(.separator())
        }
        for duration in KeepAwake.choices {
            menu.addItem(ActionItem(KeepAwake.title(duration, language: language)) { keepAwake.turnOn(for: duration) })
        }
        return menu
    }

    private func timerMenu(_ countdown: TimerModel, language: SettingsLanguage) -> NSMenu {
        let menu = NSMenu()
        let timer = countdown.timer
        if timer.state == .finished, let focus = timer.focus {
            menu.addItem(ActionItem(NotchTimerView.nextTitle(focus, language: language)) { countdown.advance() })
            menu.addItem(ActionItem(language.text("結束")) { countdown.reset() })
        } else if timer.isRunning || timer.isPaused {
            menu.addItem(withTitle: NotchTimerView.remainingTitle(timer, at: .now, language: language),
                         action: nil, keyEquivalent: "").isEnabled = false
            menu.addItem(ActionItem(language.text(timer.isRunning ? "暫停" : "繼續")) {
                if countdown.timer.isRunning { countdown.pause() } else { countdown.start() }
            })
            menu.addItem(ActionItem(language.text(timer.focus == nil ? "取消" : "結束")) { countdown.reset() })
        } else {
            for seconds in CountdownTimer.presets {
                menu.addItem(ActionItem(language.format("%@ 分", "\(Int(seconds / 60))")) {
                    countdown.setMode(.timer)
                    countdown.setDuration(seconds)
                    countdown.start()
                })
            }
            menu.addItem(.separator())
            menu.addItem(ActionItem(language.format("專注 %@ 分", "\(Int(countdown.focusLength / 60))")) {
                countdown.setMode(.focus)
                countdown.start()
            })
        }
        return menu
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, key: String = "", isOn: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(choose), keyEquivalent: key)
        target = self
        state = isOn ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("made in code only") }

    @objc private func choose() { run() }
}
