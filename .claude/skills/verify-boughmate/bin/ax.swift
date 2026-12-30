// Drives a running Boughmate through the macOS Accessibility API.
// Built and called by verify-boughmate; every command takes the target pid first.
import AppKit
import ApplicationServices

func attr(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func text(_ element: AXUIElement, _ name: String) -> String {
    guard let value = attr(element, name) else { return "" }
    if let string = value as? String { return string }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
}

/// Top-left screen coordinates, the same space `screencapture -R` uses.
func frame(_ element: AXUIElement) -> CGRect? {
    guard let position = attr(element, kAXPositionAttribute), let size = attr(element, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, extent = CGSize.zero
    AXValueGetValue(position as! AXValue, .cgPoint, &point)
    AXValueGetValue(size as! AXValue, .cgSize, &extent)
    return CGRect(origin: point, size: extent)
}

func children(_ element: AXUIElement) -> [AXUIElement] {
    (attr(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
}

func describe(_ element: AXUIElement) -> String {
    let role = text(element, kAXRoleAttribute)
    let label = text(element, kAXDescriptionAttribute)
    let title = text(element, kAXTitleAttribute)
    let value = text(element, kAXValueAttribute)
    var parts = [role]
    if !label.isEmpty { parts.append("label=\"\(label)\"") }
    if !title.isEmpty { parts.append("title=\"\(title)\"") }
    if !value.isEmpty { parts.append("value=\"\(value)\"") }
    if let f = frame(element) {
        parts.append(String(format: "@%.0f,%.0f %.0fx%.0f", f.minX, f.minY, f.width, f.height))
    }
    return parts.joined(separator: " ")
}

func walk(_ element: AXUIElement, depth: Int = 0, limit: Int = 40, visit: (AXUIElement, Int) -> Void) {
    visit(element, depth)
    guard depth < limit else { return }
    for child in children(element) { walk(child, depth: depth + 1, limit: limit, visit: visit) }
}

/// The app's windows; `--window menubar` searches the status item and its open menu instead.
func roots(_ app: AXUIElement, window: String?) -> [AXUIElement] {
    if window == "menubar" { return [attr(app, "AXExtrasMenuBar")].compactMap { $0 as! AXUIElement? } }
    let windows = (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    guard let window else { return windows }
    return windows.filter { text($0, kAXTitleAttribute) == window }
}

func matches(_ element: AXUIElement, label: String, role: String?) -> Bool {
    if let role, text(element, kAXRoleAttribute) != role { return false }
    // "CPU*" matches a label that goes on with a live reading.
    if label.hasSuffix("*") {
        let start = String(label.dropLast())
        return text(element, kAXDescriptionAttribute).hasPrefix(start) || text(element, kAXTitleAttribute).hasPrefix(start)
    }
    if text(element, kAXDescriptionAttribute) == label || text(element, kAXTitleAttribute) == label { return true }
    // Plain text and pop-up buttons carry their words in the value.
    return [kAXStaticTextRole, kAXPopUpButtonRole].contains(text(element, kAXRoleAttribute))
        && text(element, kAXValueAttribute) == label
}

func find(_ app: AXUIElement, label: String, role: String?, window: String?) -> [AXUIElement] {
    var found: [AXUIElement] = []
    for root in roots(app, window: window) {
        walk(root) { element, _ in if matches(element, label: label, role: role) { found.append(element) } }
    }
    return found
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

func option(_ name: String, in args: inout [String]) -> String? {
    guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
    let value = args[index + 1]
    args.removeSubrange(index...index + 1)
    return value
}

func click(at point: CGPoint) {
    let source = CGEventSource(stateID: .hidSystemState)
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        usleep(60_000)
    }
}

/// Drags in steps like a hand would, then puts the pointer back where it was.
func drag(from start: CGPoint, by offset: CGSize) {
    let source = CGEventSource(stateID: .hidSystemState)
    let before = CGEvent(source: nil)?.location
    func post(_ type: CGEventType, _ point: CGPoint) {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(20_000)
    }
    post(.mouseMoved, start)
    usleep(150_000)
    post(.leftMouseDown, start)
    let steps = 20
    for step in 1...steps {
        let part = CGFloat(step) / CGFloat(steps)
        post(.leftMouseDragged, CGPoint(x: start.x + offset.width * part, y: start.y + offset.height * part))
    }
    usleep(150_000)
    post(.leftMouseUp, CGPoint(x: start.x + offset.width, y: start.y + offset.height))
    if let before { CGWarpMouseCursorPosition(before) }
}

var args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    fail("usage: ax displays | ax <tree|windows|find|frame|press|menu|select|click|hover|drag|increment|decrement|set> <pid> …")
}
args.removeFirst()

if command == "displays" {
    // One line per screen: UUID (the value of notch.preferredDisplayID), notch height, frame, name.
    for screen in NSScreen.screens {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! NSNumber
        let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? "?"
        let f = screen.frame
        print("\(uuid)\tnotch=\(Int(screen.safeAreaInsets.top))\t\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))\t\(screen.localizedName)")
    }
    exit(0)
}

guard AXIsProcessTrusted() else { fail("FAIL this terminal lacks Accessibility permission (System Settings → Privacy & Security → Accessibility)") }
guard let pidText = args.first, let pid = pid_t(pidText) else { fail("missing pid") }
args.removeFirst()
let app = AXUIElementCreateApplication(pid)
let window = option("--window", in: &args)
let role = option("--role", in: &args)
let index = option("--index", in: &args).flatMap(Int.init) ?? 0

func target() -> AXUIElement {
    guard let label = args.first else { fail("missing label") }
    let found = find(app, label: label, role: role, window: window)
    guard index < found.count else { fail("FAIL no element labelled \"\(label)\" (found \(found.count))") }
    return found[index]
}

switch command {
case "windows":
    for w in roots(app, window: nil) { print(describe(w) + " title=\"\(text(w, kAXTitleAttribute))\"") }
case "tree":
    let depth = option("--depth", in: &args).flatMap(Int.init) ?? 40
    for root in roots(app, window: window) {
        walk(root, limit: depth) { element, level in print(String(repeating: "  ", count: level) + describe(element)) }
    }
case "find":
    let label = args.first ?? ""
    for element in find(app, label: label, role: role, window: window) { print(describe(element)) }
case "frame":
    guard let f = frame(target()) else { fail("FAIL element has no frame") }
    print("\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))")
case "press":
    let result = AXUIElementPerformAction(target(), kAXPressAction as CFString)
    guard result == .success else { fail("FAIL AXPress returned \(result.rawValue); try `click`") }
case "menu":
    // Opens the element's context menu and presses one item. The app tracks the open menu, so the
    // first call may time out although the menu is up; the item is looked for either way.
    let element = target()
    guard args.count >= 2 else { fail("usage: ax menu <pid> <label> <item>") }
    AXUIElementSetMessagingTimeout(element, 0.5)
    func openItems() -> [AXUIElement] {
        var found: [AXUIElement] = []
        for root in children(app).filter({ text($0, kAXRoleAttribute) != kAXMenuBarRole }) + children(element) {
            walk(root) { each, _ in if text(each, kAXRoleAttribute) == kAXMenuItemRole { found.append(each) } }
        }
        return found
    }
    var item: AXUIElement?
    var seen: [String] = []
    // The panel's own menu (設定⋯) sometimes opens in place of the element's; close it and ask again.
    for _ in 0..<4 where item == nil {
        AXUIElementPerformAction(element, kAXShowMenuAction as CFString)
        for _ in 0..<6 where item == nil {
            usleep(100_000)
            item = openItems().first { text($0, kAXTitleAttribute) == args[1] }
        }
        if item == nil {
            seen = openItems().map { text($0, kAXTitleAttribute) }
            if let menu = openItems().first.flatMap({ attr($0, kAXParentAttribute) }) {
                AXUIElementPerformAction(menu as! AXUIElement, kAXCancelAction as CFString)
                usleep(200_000)
            }
        }
    }
    guard let item else { fail("FAIL no context menu item \"\(args[1])\"; the open menu had: \(seen.joined(separator: ", "))") }
    guard (attr(item, kAXEnabledAttribute) as? Bool) != false else {
        if let menu = attr(item, kAXParentAttribute) { AXUIElementPerformAction(menu as! AXUIElement, kAXCancelAction as CFString) }
        fail("FAIL menu item \"\(args[1])\" is disabled")
    }
    let pressed = AXUIElementPerformAction(item, kAXPressAction as CFString)
    guard pressed == .success else { fail("FAIL pressing the menu item returned \(pressed.rawValue)") }
case "drag":
    // drag <label> <dx> <dy> [--corner]: a real drag from the center, or from the resize handle at the bottom right.
    let corner = args.firstIndex(of: "--corner").map { args.remove(at: $0) } != nil
    guard let f = frame(target()) else { fail("FAIL element has no frame") }
    guard args.count >= 3, let dx = Double(args[1]), let dy = Double(args[2]) else { fail("usage: ax drag <pid> <label> <dx> <dy> [--corner]") }
    drag(from: corner ? CGPoint(x: f.maxX - 14, y: f.maxY - 14) : CGPoint(x: f.midX, y: f.midY), by: CGSize(width: dx, height: dy))
case "select":
    // Selects the list row holding the label. The window's sidebar is made of buttons, which are pressed.
    let labelled = target()
    if text(labelled, kAXRoleAttribute) == kAXButtonRole {
        guard AXUIElementPerformAction(labelled, kAXPressAction as CFString) == .success else { fail("FAIL pressing the entry failed") }
        break
    }
    var element: AXUIElement? = labelled
    while let current = element, text(current, kAXRoleAttribute) != kAXRowRole {
        element = attr(current, kAXParentAttribute).map { $0 as! AXUIElement }
    }
    guard let row = element else { fail("FAIL the label is not inside a list row") }
    let result = AXUIElementSetAttributeValue(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
    guard result == .success else { fail("FAIL selecting the row returned \(result.rawValue)") }
case "increment", "decrement":
    let action = command == "increment" ? kAXIncrementAction : kAXDecrementAction
    let element = target()
    let times = option("--times", in: &args).flatMap(Int.init) ?? 1
    for _ in 0..<times { AXUIElementPerformAction(element, action as CFString); usleep(80_000) }
    print(text(element, kAXValueAttribute))
case "set":
    let element = target()
    guard args.count >= 2, let number = Double(args[1]) else { fail("usage: ax set <pid> <label> <number>") }
    let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, number as CFNumber)
    guard result == .success else { fail("FAIL setting value returned \(result.rawValue)") }
    print(text(element, kAXValueAttribute))
case "click", "hover":
    // A real pointer event: moves the user's cursor. Use for gestures AXPress does not reach.
    guard let f = frame(target()) else { fail("FAIL element has no frame") }
    let point = CGPoint(x: f.midX, y: f.midY)
    if command == "click" { click(at: point) } else {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
default:
    fail("unknown command \(command)")
}
