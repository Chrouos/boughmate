import AppKit

/// The menu bar's menus while the window is open and Boughmate is an ordinary app: without them
/// ⌘W, ⌘C and the rest would do nothing.
@MainActor
enum AppMenu {
    static func make(for controller: NotchController) -> NSMenu {
        let language = controller.settingsLanguage
        let main = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
        }
        func standard(_ title: String, _ action: String, _ key: String) -> NSMenuItem {
            NSMenuItem(title: title, action: Selector(action), keyEquivalent: key)
        }
        add("Boughmate", [
            ActionItem(language.text("設定⋯"), key: ",") { [unowned controller] in controller.showSettings() },
            .separator(),
            standard(language.text("隱藏 Boughmate"), "hide:", "h"),
            ActionItem(language.text("結束 Boughmate"), key: "q") { NSApp.terminate(nil) }
        ])
        add(language.text("編輯"), [
            standard(language.text("復原"), "undo:", "z"), standard(language.text("重做"), "redo:", "Z"), .separator(),
            standard(language.text("剪下"), "cut:", "x"), standard(language.text("拷貝"), "copy:", "c"),
            standard(language.text("貼上"), "paste:", "v"), standard(language.text("全選"), "selectAll:", "a")
        ])
        add(language.text("視窗"), [
            standard(language.text("縮到最小"), "performMiniaturize:", "m"), standard(language.text("關閉視窗"), "performClose:", "w")
        ])
        return main
    }
}
