import Carbon
import Foundation

final class HotkeyManager {
    enum Action: UInt32 {
        case polishSelection = 1
        case polishFullText = 2
    }

    private var hotKeyRefs: [Action: EventHotKeyRef] = [:]
    private var callbacks: [Action: @MainActor () -> Void] = [:]
    private var eventHandler: EventHandlerRef?

    func register(shortcut: KeyboardShortcut, action: Action, handler: @escaping @MainActor () -> Void) throws {
        try installHandlerIfNeeded()

        unregister(action: action)

        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: fourCharCode("POLR"), id: action.rawValue)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        guard status == noErr, let hotKeyRef else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }

        hotKeyRefs[action] = hotKeyRef
        callbacks[action] = handler
    }

    func unregisterAll() {
        for action in hotKeyRefs.keys {
            unregister(action: action)
        }
    }

    private func unregister(action: Action) {
        if let hotKeyRef = hotKeyRefs[action] {
            UnregisterEventHotKey(hotKeyRef)
            hotKeyRefs[action] = nil
        }
        callbacks[action] = nil
    }

    private func installHandlerIfNeeded() throws {
        guard eventHandler == nil else {
            return
        }

        let eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData in
                guard let userData, let eventRef else {
                    return noErr
                }

                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                return manager.handleHotKey(eventRef)
            },
            1,
            [eventSpec],
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )

        guard status == noErr else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    private func handleHotKey(_ event: EventRef) -> OSStatus {
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )

        guard status == noErr, let action = Action(rawValue: hotKeyID.id), let callback = callbacks[action] else {
            return noErr
        }

        Task { @MainActor in
            callback()
        }
        return noErr
    }
}

private func fourCharCode(_ string: String) -> FourCharCode {
    string.utf16.reduce(0) { ($0 << 8) + FourCharCode($1) }
}
