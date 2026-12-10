import AppKit
import Carbon.HIToolbox

/// The shortcut that opens and closes the panel from any app.
enum PanelShortcut: String, CaseIterable {
    case off, controlOptionSpace, controlOptionB, controlOptionN

    var title: String {
        switch self {
        case .off: "關閉"
        case .controlOptionSpace: "⌃⌥Space"
        case .controlOptionB: "⌃⌥B"
        case .controlOptionN: "⌃⌥N"
        }
    }

    var key: (code: Int, modifiers: Int)? {
        let controlOption = controlKey | optionKey
        return switch self {
        case .off: nil
        case .controlOptionSpace: (kVK_Space, controlOption)
        case .controlOptionB: (kVK_ANSI_B, controlOption)
        case .controlOptionN: (kVK_ANSI_N, controlOption)
        }
    }
}

/// System-wide shortcuts through Carbon hot keys, which need no Accessibility permission.
///
/// A registered key reaches Boughmate instead of the frontmost app, so shortcuts that are also
/// common in other apps, such as Esc and ⌘1, are registered only while the panel has asked for them.
@MainActor
final class GlobalHotKeys {
    private var references: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x4247_4D54 // "BGMT"

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard status == noErr else { return status }
            let id = key.id
            let hotKeys = Unmanaged<GlobalHotKeys>.fromOpaque(userData).takeUnretainedValue()
            // Carbon delivers hot keys on the main thread's event loop.
            MainActor.assumeIsolated { hotKeys.actions[id]?() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Registers the key, replacing any earlier one with the same id. Returns false if macOS refused it.
    @discardableResult
    func register(id: UInt32, code: Int, modifiers: Int, action: @escaping () -> Void) -> Bool {
        unregister(id: id)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(code), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        references[id] = reference
        actions[id] = action
        return true
    }

    func unregister(id: UInt32) {
        if let reference = references.removeValue(forKey: id) { UnregisterEventHotKey(reference) }
        actions[id] = nil
    }

    func unregisterAll() {
        references.keys.forEach(unregister)
    }

    func isRegistered(id: UInt32) -> Bool { references[id] != nil }
}
