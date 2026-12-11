import AppKit
import Carbon

@main @MainActor
struct KeyboardTests {
    static func main() throws {
        _ = NSApplication.shared
        let sources = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
        func layout(_ id: String) throws -> NativeKeyboardLayout {
            let source = sources.first {
                guard let p = TISGetInputSourceProperty($0, kTISPropertyInputSourceID) else { return false }
                return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String == id
            }!
            return try NativeKeyboardLayout(inputSource: source)
        }
        let us = try layout("com.apple.keylayout.US")
        let text = Array("abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789 `~!@#$%^&*()-_=+[{]}\\|;:'\",<.>/?\n")
        let map = try us.strokes(for: text)
        assert(map["a"]?.keyCode == CGKeyCode(kVK_ANSI_A) && map["a"]?.flags.isEmpty == true)
        assert(map["Z"]?.keyCode == CGKeyCode(kVK_ANSI_Z) && map["Z"]?.flags == .maskShift)
        assert(map["?"]?.keyCode == CGKeyCode(kVK_ANSI_Slash) && map["?"]?.flags == .maskShift)
        assert(map["\n"]?.keyCode == CGKeyCode(kVK_Return) && map["\n"]?.flags.isEmpty == true)
        for character in text where character != "\n" {
            let stroke = map[character]!
            let result = us.translation(keyCode: stroke.keyCode, modifiers: stroke.modifiers)!
            assert(result.deadKey == 0 && result.text.utf16.elementsEqual(String(character).utf16))
        }
        for unsupported in ["👋🏽", "é", "e\u{301}"] {
            do { _ = try us.strokes(for: Array(unsupported)); assertionFailure("must reject \(unsupported)") }
            catch NativeKeyboardError.unsupported { }
        }
        let option = try us.strokes(for: Array("©"))["©"]!
        assert(option.flags == .maskAlternate)
        guard let source = CGEventSource(stateID: .privateState) else { throw NativeKeyboardError.eventCreation }
        for stroke in [map["a"]!, map["Z"]!, option,
                       NativeStroke(keyCode: 1, modifiers: UInt32((shiftKey | optionKey) >> 8), output: "test")] {
            let pair = try stroke.events(source: source, keyboardType: us.keyboardType)
            assert(pair.down.last!.type == .keyDown && pair.up.first!.type == .keyUp)
            assert(pair.down.last!.getIntegerValueField(.keyboardEventKeycode) == Int64(stroke.keyCode))
            assert(pair.up.first!.getIntegerValueField(.keyboardEventKeycode) == Int64(stroke.keyCode))
            assert(pair.down.last!.flags == stroke.flags && pair.up.first!.flags == stroke.flags)
            assert(pair.up.last!.flags.isEmpty)
            assert(pair.down.count == pair.up.count)
            assert(pair.down.dropLast().allSatisfy { $0.type == .flagsChanged })
            assert(pair.up.dropFirst().allSatisfy { $0.type == .flagsChanged })
        }
        let dvorak = try layout("com.apple.keylayout.Dvorak")
        let alternate = try dvorak.strokes(for: text)
        assert(alternate["q"]?.keyCode == CGKeyCode(kVK_ANSI_X))
        assert(alternate["?"]?.keyCode != map["?"]?.keyCode)
        let german = try layout("com.apple.keylayout.German")
        let de = try german.strokes(for: Array("zZyYäÄöÖüÜß"))
        assert(de["z"]?.keyCode == CGKeyCode(kVK_ANSI_Y) && de["y"]?.keyCode == CGKeyCode(kVK_ANSI_Z))
        for (character, stroke) in de where character != "\n" {
            assert(german.translation(keyCode: stroke.keyCode, modifiers: stroke.modifiers)?.text == String(character))
        }
        let current = try NativeKeyboardLayout.current()
        assert(current.isCurrent)
        print("PASS: native key mapping (US, Dvorak, German), case/punctuation/Option, unsupported Unicode/dead keys, balanced modifier and key releases; active layout \(current.name)")
    }
}
