import AppKit
import Carbon

@MainActor
final class GlobalHotkeys {
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let action: (UInt32) -> Void
    private(set) var ready = false

    init(action: @escaping (UInt32) -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                          EventParamType(typeEventHotKeyID), nil,
                                          MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard result == noErr else { return result }
            let owner = Unmanaged<GlobalHotkeys>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { owner.action(id.id) }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else { return }
        for (id, code) in [(UInt32(1), UInt32(kVK_ANSI_P)), (UInt32(2), UInt32(kVK_ANSI_Period)), (UInt32(3), UInt32(kVK_Return))] {
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(code, UInt32(cmdKey | optionKey),
                                            EventHotKeyID(signature: 0x4B54494B, id: id),
                                            GetApplicationEventTarget(), 0, &ref)
            guard result == noErr, let ref else {
                for registered in refs { UnregisterEventHotKey(registered) }
                refs.removeAll()
                return
            }
            refs.append(ref)
        }
        ready = true
    }

    deinit {
        for ref in refs { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
