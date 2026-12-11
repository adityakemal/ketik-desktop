import AppKit
import SwiftUI
import ApplicationServices
import Carbon

@MainActor
final class TypingController: ObservableObject {
    @Published var text = "" {
        didSet {
            characterCount = text.count
            preparedCharacterCount = TypingSession.normalize(text, sendReturn: true).count
        }
    }
    @Published private(set) var characterCount = 0
    @Published var wordsPerMinute = 50.0
    @Published var sendReturn = false
    @Published private(set) var session = TypingSession()
    @Published private(set) var status = "Tempel teks, lalu klik Mulai."
    @Published private(set) var trusted = AXIsProcessTrusted()
    @Published private(set) var secondsLeft = 5
    @Published private(set) var targetName = ""
    @Published private(set) var shortcutError: String?

    private var pending: DispatchWorkItem?
    private var releaseKey: (() -> Void)?
    private var hotkeys: GlobalHotkeys?
    private var observers: [NSObjectProtocol] = []
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var timings: [KeystrokeTiming] = []
    private var preparedCharacterCount = 0

    var active: Bool { session.isActive }
    var estimatedMinutes: Int {
        let typing = Double(max(0, preparedCharacterCount - 1)) * TypingRhythm.secondsPerCharacter(at: wordsPerMinute)
        return max(1, Int(ceil((typing + 5.16) / 60)))
    }

    func setup() {
        guard hotkeys == nil else { return }
        hotkeys = GlobalHotkeys { [weak self] id in
            if id == 1 { self?.togglePause() }
            else { self?.stop() }
        }
        if hotkeys?.ready != true {
            shortcutError = "Shortcut tidak tersedia. Tutup aplikasi lain yang memakai ⌘⌥P atau ⌘⌥., lalu buka ulang Ketik."
        }
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkActivation() }
        })
        observers.append(workspace.addObserver(forName: NSWorkspace.willSleepNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause("Dijeda karena Mac akan tidur.") }
        })
        observers.append(workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause("Dijeda karena sesi Mac tidak aktif.") }
        })
        NSApp.disableRelaunchOnLogin()
    }

    func refreshPermission() { trusted = AXIsProcessTrusted() }

    func openPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }

    func start() {
        guard !active else { return }
        cancelPending()
        refreshPermission()
        guard trusted else {
            status = "Aktifkan Ketik di Accessibility, lalu klik Cek izin."
            openPermission()
            return
        }
        guard shortcutError == nil else { return }
        do {
            try session.prepare(text, sendReturn: sendReturn)
            var random = SystemRandomNumberGenerator()
            timings = TypingRhythm.plan(boundaries: session.boundaries, wordsPerMinute: wordsPerMinute, using: &random)
            targetName = ""
            countdown()
        } catch { status = error.localizedDescription }
    }

    private func schedule(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
        pending?.cancel()
        let item = DispatchWorkItem { MainActor.assumeIsolated { action() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func countdown() {
        secondsLeft = 5
        status = targetName.isEmpty ? "Klik input tujuan. Mulai dalam 5 detik…" : "Kembali ke \(targetName). Lanjut dalam 5 detik…"
        countdownTick()
    }

    private func countdownTick() {
        schedule(1) { [weak self] in
            guard let self, self.session.phase == .countdown else { return }
            self.secondsLeft -= 1
            if self.secondsLeft > 0 {
                self.status = "Klik input \(self.targetName.isEmpty ? "tujuan" : self.targetName). Mulai dalam \(self.secondsLeft) detik…"
                self.countdownTick()
                return
            }
            let target = NSWorkspace.shared.frontmostApplication
            guard self.session.begin(frontmostPID: target?.processIdentifier, ownPID: self.ownPID) else {
                self.status = self.targetName.isEmpty
                    ? "Belum ada aplikasi tujuan. Fokuskan input, lalu tekan ⌘⌥P."
                    : "Kembali ke \(self.targetName), lalu tekan ⌘⌥P."
                return
            }
            self.targetName = target?.localizedName ?? "aplikasi tujuan"
            self.status = "Mengetik di \(self.targetName)…"
            self.typeNext()
        }
    }

    private func checkActivation() {
        refreshPermission()
        guard session.phase == .running else { return }
        if !session.checkTarget(NSWorkspace.shared.frontmostApplication?.processIdentifier) {
            cancelPending()
            status = "Dijeda: aplikasi berubah. Kembali ke \(targetName), lalu ⌘⌥P."
        }
    }

    private func typeNext() {
        guard session.phase == .running else { return }
        guard session.checkTarget(NSWorkspace.shared.frontmostApplication?.processIdentifier) else {
            cancelPending()
            status = "Dijeda: aplikasi berubah. Kembali ke \(targetName), lalu ⌘⌥P."
            return
        }
        guard AXIsProcessTrusted() else {
            trusted = false
            pause("Izin Accessibility berubah. Aktifkan kembali sebelum melanjutkan.")
            return
        }
        let modifiers = CGEventSource.flagsState(.combinedSessionState)
        if !modifiers.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty {
            pause("Dijeda: tombol modifier ditekan. Lepaskan tombol, lalu ⌘⌥P.")
            return
        }
        guard let character = session.nextCharacter, let pid = session.targetPID else { return }
        let keyCode: CGKeyCode = character == "\n" ? 36 : 0
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            pause("Event keyboard gagal dibuat. Tekan ⌘⌥P untuk mencoba lagi.")
            return
        }
        if character != "\n" {
            let units = Array(String(character).utf16)
            units.withUnsafeBufferPointer {
                down.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress)
                up.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress)
            }
        }
        down.flags = []
        up.flags = []
        // Route to the captured process, so a last-moment app switch cannot redirect a key.
        down.postToPid(pid)
        releaseKey = { up.postToPid(pid) }
        let timing = timings[session.index]
        session.didSendCharacter()
        let nextKeyDeadline = DispatchTime.now() + timing.interval
        schedule(timing.hold) { [weak self] in
            guard let self else { return }
            self.releaseKey?()
            self.releaseKey = nil
            if self.session.phase == .finished {
                self.status = "Selesai mengirim \(self.session.index) karakter. Periksa hasil di aplikasi tujuan."
            } else if self.session.phase == .running {
                let now = DispatchTime.now().uptimeNanoseconds
                let remaining = nextKeyDeadline.uptimeNanoseconds > now
                    ? Double(nextKeyDeadline.uptimeNanoseconds - now) / 1_000_000_000
                    : 0.01
                self.schedule(max(0.01, remaining)) { [weak self] in self?.typeNext() }
            }
        }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
        releaseKey?()
        releaseKey = nil
    }

    func pause(_ message: String) {
        guard session.phase == .running || session.phase == .countdown else { return }
        cancelPending()
        session.pause()
        status = message
    }

    func togglePause() {
        switch session.phase {
        case .countdown, .running:
            pause("Dijeda. Fokuskan input tujuan, lalu tekan ⌘⌥P untuk lanjut.")
        case .paused:
            refreshPermission()
            guard trusted else {
                status = "Aktifkan izin Accessibility sebelum melanjutkan."
                return
            }
            session.armResume()
            countdown()
        default: break
        }
    }

    func stop() {
        guard active || releaseKey != nil else { return }
        cancelPending()
        session.stop()
        status = "Dihentikan setelah \(session.index) karakter. Mulai akan mengetik ulang dari awal."
    }
}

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
        for (id, code) in [(UInt32(1), UInt32(kVK_ANSI_P)), (UInt32(2), UInt32(kVK_ANSI_Period))] {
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

struct ContentView: View {
    @ObservedObject var model: TypingController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Ketik").font(.largeTitle.weight(.semibold))
                Text("Tempel di sini. Ketik perlahan di aplikasi pilihanmu.")
                    .foregroundStyle(.secondary)
            }

            if !model.trusted {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "hand.raised").font(.title2)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Izinkan akses keyboard").fontWeight(.semibold)
                        Text("Aktifkan Ketik di System Settings → Privacy & Security → Accessibility.")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Buka pengaturan") { model.openPermission() }
                            Button("Cek izin") { model.refreshPermission() }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Teks yang akan diketik").fontWeight(.medium)
                    Spacer()
                    Text("\(model.characterCount) karakter").foregroundStyle(.secondary).monospacedDigit()
                }
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.text)
                        .font(.system(size: 15))
                        .autocorrectionDisabled()
                        .padding(6)
                        .disabled(model.active)
                        .accessibilityLabel("Teks yang akan diketik")
                    if model.text.isEmpty {
                        Text("Tempel teks panjang di sini…")
                            .foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 14)
                            .allowsHitTesting(false)
                    }
                }
                .frame(minHeight: 150)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text("Target tempo").frame(width: 85, alignment: .leading)
                    Slider(value: $model.wordsPerMinute, in: 15...150, step: 5)
                        .accessibilityLabel("Target kecepatan termasuk jeda otomatis, dalam kata per menit")
                    Text("\(Int(model.wordsPerMinute)) kata/menit")
                        .monospacedDigit().frame(width: 120, alignment: .trailing)
                }
                HStack {
                    Text("Ritme alami, termasuk jeda kata, kalimat, dan paragraf.")
                    Spacer()
                    if !model.text.isEmpty { Text("± \(model.estimatedMinutes) menit") }
                }
                .font(.caption).foregroundStyle(.secondary)
                Toggle("Kirim Enter untuk baris baru", isOn: $model.sendReturn)
                Text(model.sendReturn
                     ? "Enter bisa mengirim pesan/formulir. Pastikan input tujuan mendukung banyak baris."
                     : "Baris baru menjadi spasi. Tab selalu menjadi empat spasi.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .disabled(model.active)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text(model.status).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                if model.session.characters.count > 0 {
                    ProgressView(value: Double(model.session.index), total: Double(model.session.characters.count))
                        .accessibilityLabel("Progres karakter dikirim")
                    Text("\(model.session.index) / \(model.session.characters.count) karakter dikirim")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                if let error = model.shortcutError {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("⌘⌥P  Jeda / lanjut     ⌘⌥.  Stop").font(.callout)
                        Text("Mulai dalam 5 detik. Klik input tujuan selama hitung mundur.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 10)
                    if model.active {
                        Button("Stop") { model.stop() }
                        Button(model.session.phase == .paused ? "Lanjut" : "Jeda") { model.togglePause() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("Mulai") { model.start() }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.shortcutError != nil)
                    }
                }
            }
        }
        .padding(24)
        .frame(minWidth: 640, minHeight: 600)
        .onAppear { model.setup() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshPermission()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: TypingController?
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps: true) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { model?.stop() }
}

@main
struct KetikApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = TypingController()

    var body: some Scene {
        Window("Ketik", id: "main") {
            ContentView(model: model).onAppear { delegate.model = model }
        }
        .defaultSize(width: 760, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(after: .appInfo) {
                Button("Pengaturan Accessibility…") { model.openPermission() }
            }
        }
    }
}
