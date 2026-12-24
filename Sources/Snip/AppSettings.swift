import AppKit
import Carbon
import Foundation

struct Hotkey: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let regionDefault = Hotkey(keyCode: UInt32(kVK_ANSI_6), carbonModifiers: UInt32(cmdKey | shiftKey))
    static let scrollDefault = Hotkey(keyCode: UInt32(kVK_ANSI_7), carbonModifiers: UInt32(cmdKey | shiftKey))

    var displayString: String {
        var parts = ""
        if carbonModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        parts += Self.keyName(for: keyCode)
        return parts
    }

    static func from(event: NSEvent) -> Hotkey? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        guard carbon != 0 else { return nil }
        return Hotkey(keyCode: UInt32(event.keyCode), carbonModifiers: carbon)
    }

    static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
            UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
            UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
            UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
            UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
            UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
            UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
            UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
            UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
            UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
            UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
            UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
            UInt32(kVK_ANSI_9): "9",
            UInt32(kVK_Space): "Space",
            UInt32(kVK_Return): "Return",
            UInt32(kVK_Escape): "Esc",
            UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
            UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
            UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
            UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
        ]
        return map[keyCode] ?? "Key\(keyCode)"
    }
}

@MainActor
final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let regionHotkey = "regionHotkey"
        static let scrollHotkey = "scrollHotkey"
        static let saveDirectory = "saveDirectory"
        static let copyToClipboard = "copyToClipboard"
        static let copyRegionToClipboard = "copyRegionToClipboard"
        static let copyScrollToClipboard = "copyScrollToClipboard"
        static let annotationColor = "annotationColor"
    }

    var regionHotkey: Hotkey {
        get { decode(Hotkey.self, key: Keys.regionHotkey) ?? .regionDefault }
        set { encode(newValue, key: Keys.regionHotkey) }
    }

    var scrollHotkey: Hotkey {
        get { decode(Hotkey.self, key: Keys.scrollHotkey) ?? .scrollDefault }
        set { encode(newValue, key: Keys.scrollHotkey) }
    }

    var saveDirectory: URL {
        get {
            if let path = defaults.string(forKey: Keys.saveDirectory) {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
            let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Pictures")
            return pictures.appendingPathComponent("Snip", isDirectory: true)
        }
        set {
            defaults.set(newValue.path, forKey: Keys.saveDirectory)
        }
    }

    var copyToClipboard: Bool {
        get {
            if defaults.object(forKey: Keys.copyToClipboard) == nil { return true }
            return defaults.bool(forKey: Keys.copyToClipboard)
        }
        set { defaults.set(newValue, forKey: Keys.copyToClipboard) }
    }

    var copyRegionToClipboard: Bool {
        get { defaults.bool(forKey: Keys.copyRegionToClipboard) }
        set { defaults.set(newValue, forKey: Keys.copyRegionToClipboard) }
    }

    var copyScrollToClipboard: Bool {
        get { defaults.bool(forKey: Keys.copyScrollToClipboard) }
        set { defaults.set(newValue, forKey: Keys.copyScrollToClipboard) }
    }

    var annotationColor: NSColor {
        get {
            if let data = defaults.data(forKey: Keys.annotationColor),
               let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
                return color
            }
            return .systemRed
        }
        set {
            if let data = try? NSKeyedArchiver.archivedData(withRootObject: newValue, requiringSecureCoding: true) {
                defaults.set(data, forKey: Keys.annotationColor)
            }
        }
    }

    func ensureSaveDirectory() throws {
        try FileManager.default.createDirectory(at: saveDirectory, withIntermediateDirectories: true)
    }

    private func encode<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
