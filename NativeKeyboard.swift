import AppKit
import Carbon

enum NativeKeyboardError: LocalizedError {
    case unavailable
    case unsupported(Character, String)
    case eventCreation

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Pilih layout keyboard langsung seperti ABC atau U.S. Input method/IME belum didukung."
        case let .unsupported(character, layout):
            return "Karakter “\(character)” tidak tersedia sebagai satu tombol di layout \(layout). Ubah teks atau layout, lalu Mulai. Emoji dan rangkaian dead key belum didukung."
        case .eventCreation:
            return "Event keyboard gagal dibuat. Tekan ⌘⌥P untuk mencoba lagi."
        }
    }
}

struct NativeStroke: Sendable {
    let keyCode: CGKeyCode
    let modifiers: UInt32
    let output: String

    var flags: CGEventFlags {
        var flags = CGEventFlags()
        if modifiers & UInt32(shiftKey >> 8) != 0 { flags.insert(.maskShift) }
        if modifiers & UInt32(optionKey >> 8) != 0 { flags.insert(.maskAlternate) }
        return flags
    }

    // Create the entire pair before posting anything, so failures cannot leave a modifier held.
    func events(source: CGEventSource, keyboardType: UInt32) throws -> (down: [CGEvent], up: [CGEvent]) {
        func event(_ code: CGKeyCode, _ pressed: Bool, _ flags: CGEventFlags, modifier: Bool = false) throws -> CGEvent {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: pressed) else {
                throw NativeKeyboardError.eventCreation
            }
            if modifier { event.type = .flagsChanged }
            event.flags = flags
            event.setIntegerValueField(.keyboardEventKeyboardType, value: Int64(keyboardType))
            event.setIntegerValueField(.keyboardEventAutorepeat, value: 0)
            return event
        }
        let modifiers: [(CGKeyCode, CGEventFlags)] = [(CGKeyCode(kVK_Shift), .maskShift),
                                                       (CGKeyCode(kVK_Option), .maskAlternate)]
            .filter { flags.contains($0.1) }
        var down: [CGEvent] = []
        var up: [CGEvent] = []
        var current = CGEventFlags()
        for (code, flag) in modifiers {
            current.insert(flag)
            down.append(try event(code, true, current, modifier: true))
        }
        down.append(try event(keyCode, true, current))
        up.append(try event(keyCode, false, current))
        for (code, flag) in modifiers.reversed() {
            current.remove(flag)
            up.append(try event(code, false, current, modifier: true))
        }
        return (down, up)
    }

    static func post(_ events: [CGEvent]) {
        for event in events {
            event.timestamp = CGEventTimestamp(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
            event.post(tap: .cghidEventTap)
        }
    }
}

struct NativeKeyboardLayout: Sendable {
    let id: String
    let name: String
    let data: Data
    let keyboardType: UInt32

    init(inputSource: TISInputSource) throws {
        func property(_ key: CFString) -> AnyObject? {
            guard let pointer = TISGetInputSourceProperty(inputSource, key) else { return nil }
            return Unmanaged<AnyObject>.fromOpaque(pointer).takeUnretainedValue()
        }
        guard let id = property(kTISPropertyInputSourceID) as? String,
              let data = property(kTISPropertyUnicodeKeyLayoutData) as? Data, !data.isEmpty,
              property(kTISPropertyInputSourceType) as? String == kTISTypeKeyboardLayout as String else {
            throw NativeKeyboardError.unavailable
        }
        self.id = id
        self.name = property(kTISPropertyLocalizedName) as? String ?? id
        self.data = data
        self.keyboardType = UInt32(LMGetKbdType())
    }

    @MainActor static func current() throws -> Self {
        try Self(inputSource: TISCopyCurrentKeyboardInputSource().takeRetainedValue())
    }

    @MainActor var isCurrent: Bool {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return false }
        let currentID = Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
        return currentID == id && UInt32(LMGetKbdType()) == keyboardType
    }

    func translation(keyCode: CGKeyCode, modifiers: UInt32) -> (text: String, deadKey: UInt32)? {
        data.withUnsafeBytes { bytes in
            guard let pointer = bytes.baseAddress else { return nil }
            var deadKey: UInt32 = 0
            var units = [UniChar](repeating: 0, count: 255)
            var length = 0
            let status = UCKeyTranslate(pointer.assumingMemoryBound(to: UCKeyboardLayout.self), keyCode,
                                        UInt16(kUCKeyActionDown), modifiers, keyboardType, 0,
                                        &deadKey, units.count, &length, &units)
            guard status == noErr else { return nil }
            return (String(utf16CodeUnits: units, count: length), deadKey)
        }
    }

    func strokes(for characters: [Character]) throws -> [Character: NativeStroke] {
        var table: [Character: NativeStroke] = [:]
        let modifierStates = [UInt32(0), UInt32(shiftKey >> 8), UInt32(optionKey >> 8), UInt32((shiftKey | optionKey) >> 8)]
        // Printable key positions only: never map navigation, function keys, or input-source switches.
        let codes = (0...50).filter { $0 != kVK_Return && $0 != kVK_Tab }
        for modifiers in modifierStates {
            for code in codes {
                try Task.checkCancellation()
                guard let result = translation(keyCode: CGKeyCode(code), modifiers: modifiers),
                      result.deadKey == 0, result.text.count == 1,
                      !result.text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || CharacterSet.illegalCharacters.contains($0) }),
                      let character = result.text.first, table[character] == nil else { continue }
                table[character] = NativeStroke(keyCode: CGKeyCode(code), modifiers: modifiers, output: result.text)
            }
        }
        table["\n"] = NativeStroke(keyCode: CGKeyCode(kVK_Return), modifiers: 0, output: "\n")
        // shortcut: reject dead-key sequences to keep Stop from leaving unfinished composition in another app.
        for (index, character) in characters.enumerated() {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            guard let stroke = table[character], stroke.output.utf16.elementsEqual(String(character).utf16) else {
                throw NativeKeyboardError.unsupported(character, name)
            }
        }
        return table
    }
}
