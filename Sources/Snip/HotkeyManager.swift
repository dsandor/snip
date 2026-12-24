import AppKit
import Carbon

@MainActor
final class HotkeyManager {
    static let shared = HotkeyManager()

    var onRegion: (() -> Void)?
    var onScroll: (() -> Void)?

    private var regionRef: EventHotKeyRef?
    private var scrollRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let signature: OSType = 0x534E4950 // 'SNIP'

    func registerFromSettings() {
        unregisterAll()
        installHandlerIfNeeded()
        regionRef = register(id: 1, hotkey: AppSettings.shared.regionHotkey)
        scrollRef = register(id: 2, hotkey: AppSettings.shared.scrollHotkey)
    }

    func unregisterAll() {
        if let regionRef {
            UnregisterEventHotKey(regionRef)
            self.regionRef = nil
        }
        if let scrollRef {
            UnregisterEventHotKey(scrollRef)
            self.scrollRef = nil
        }
    }

    fileprivate func handle(id: UInt32) {
        switch id {
        case 1: onRegion?()
        case 2: onScroll?()
        default: break
        }
    }

    private func register(id: UInt32, hotkey: Hotkey) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(
            hotkey.keyCode,
            hotkey.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status != noErr {
            NSLog("Snip: failed to register hotkey \(hotkey.displayString) status=\(status)")
            return nil
        }
        return ref
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, _ -> OSStatus in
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
            guard status == noErr else { return status }
            let id = hotKeyID.id
            DispatchQueue.main.async {
                HotkeyManager.shared.handle(id: id)
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, nil, &handlerRef)
    }
}
