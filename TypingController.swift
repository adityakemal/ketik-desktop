import AppKit
import SwiftUI
import ApplicationServices

enum TypingDestination: String, CaseIterable { case external = "Ketik ke aplikasi", practice = "Latihan" }

private struct PreparedTyping: Sendable {
    let session: TypingSession
    let actions: [TypingAction]
    let typoCount: Int
    let remaining: [Double]
    let strokes: [Character: NativeStroke]

    init(text: String, sendReturn: Bool, speed: Double, adaptive: Bool, layout: NativeKeyboardLayout?, typoRange: ClosedRange<Int>, naturalPauses: Bool) throws {
        var session = TypingSession()
        try Task.checkCancellation()
        try session.prepare(text, sendReturn: sendReturn)
        self.strokes = try layout?.strokes(for: session.characters) ?? [:]
        var random = SystemRandomNumberGenerator()
        let timings = TypingRhythm.plan(boundaries: session.boundaries, wordsPerMinute: speed,
                                        adaptive: adaptive, using: &random)
        try Task.checkCancellation()
        let neighbors = layout == nil ? TypingPlan.practiceNeighbors : TypingPlan.neighbors(keyCodes:
            self.strokes.filter { $0.value.flags.intersection([.maskAlternate]).isEmpty }.mapValues { $0.keyCode })
        let plan = try TypingPlan(characters: session.characters, boundaries: session.boundaries, timings: timings,
                                  typoRange: typoRange, naturalPauses: naturalPauses, neighbors: neighbors, using: &random)
        let actions = plan.actions
        var remaining = Array(repeating: 0.0, count: actions.count + 1)
        for index in actions.indices.reversed() {
            remaining[index] = remaining[index + 1] + actions[index].timing.interval
            if index == actions.count - 1 { remaining[index] += actions[index].timing.hold }
        }
        self.session = session
        self.actions = actions
        self.typoCount = plan.typoCount
        self.remaining = remaining
    }
}

@MainActor
final class TypingController: ObservableObject {
    @Published var text = "" {
        didSet {
            characterCount = text.count
            if !active && text != oldValue { clearResults() }
        }
    }
    @Published private(set) var characterCount = 0
    @Published var wordsPerMinute = 50.0
    @Published var adaptiveTempo = true
    @Published var sendReturn = false
    @Published var typoAmount = TypoAmount.off
    @Published var naturalPauses = true
    @Published private(set) var plannedTypos = 0
    @Published var destination = TypingDestination.external {
        didSet { if !active && destination != oldValue { clearResults() } }
    }
    @Published private(set) var session = TypingSession()
    @Published private(set) var status = "Tempel teks, lalu pilih Mulai atau Latihan."
    @Published private(set) var trusted = AXIsProcessTrusted()
    @Published private(set) var isPreparing = false
    @Published private(set) var targetName = ""
    @Published private(set) var shortcutError: String?
    @Published private(set) var liveWPM: Double?
    @Published private(set) var remainingSeconds = 0.0
    @Published private(set) var practiceText = ""
    @Published private(set) var practiceMatchesSource: Bool?

    private var generation = UUID()
    private var pending: DispatchWorkItem?
    private var releaseKey: (() -> Void)?
    private var preparation: Task<PreparedTyping, Error>?
    private var statsTimer: Timer?
    private var hotkeys: GlobalHotkeys?
    private var observers: [NSObjectProtocol] = []
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var actions: [TypingAction] = []
    private var actionIndex = 0
    private var correctionBalance = 0
    private var remaining: [Double] = []
    private var metrics = TypingMetrics()
    private var layout: NativeKeyboardLayout?
    private var strokes: [Character: NativeStroke] = [:]
    private let eventSource = CGEventSource(stateID: .privateState)
    private var armedPID: Int32?
    private var secondsLeft = 0
    private var nextKeyTime = 0.0

    private var now: Double { ProcessInfo.processInfo.systemUptime }
    var permissionSection: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return version.majorVersion == 27 && version.minorVersion < 3 ? "Device Control and Data Access" : "Accessibility"
    }
    var active: Bool { session.isActive || isPreparing }
    var isPractice: Bool { destination == .practice }
    var canStart: Bool {
        !active && (isPractice || (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && shortcutError == nil))
    }
    var tempoLabel: String {
        if adaptiveTempo {
            let range = TypingRhythm.tempoRange(at: wordsPerMinute)
            return "\(Int(range.lowerBound))–\(Int(range.upperBound)) WPM"
        }
        return "\(Int(wordsPerMinute)) WPM"
    }
    var initialEstimate: String {
        let count = isPractice ? min(600, max(70, characterCount)) : characterCount
        return Self.durationLabel(Double(max(0, count - 1)) * TypingRhythm.secondsPerCharacter(at: wordsPerMinute) + (isPractice ? 1 : 5))
    }
    static func durationLabel(_ seconds: Double) -> String {
        let total = Int(ceil(max(0, min(359_999, seconds.isFinite ? seconds : 0))))
        if total >= 3600 { return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60) }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func clearResults() {
        session = TypingSession()
        practiceMatchesSource = nil
        practiceText = ""
        liveWPM = nil
        remainingSeconds = 0
        plannedTypos = 0
        actions = []
        remaining = []
        status = "Tempel teks, lalu pilih Mulai atau Latihan."
    }

    func setup() {
        guard hotkeys == nil else { return }
        hotkeys = GlobalHotkeys { [weak self] id in
            switch id {
            case 1: self?.togglePause()
            case 2: self?.stop()
            case 3: self?.startFromFocusedInput()
            default: break
            }
        }
        if hotkeys?.ready != true {
            shortcutError = "Shortcut sedang dipakai aplikasi lain. Tutup aplikasi yang memakai ⌘⌥Return, ⌘⌥P, atau ⌘⌥., lalu buka ulang Ketik. Latihan tetap tersedia."
        }
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkActivation() }
        })
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if self?.isPreparing == true { self?.stop() }
                    else { self?.pause("Dijeda karena sesi Mac tidak aktif.") }
                }
            })
        }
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

    func start() { prepare(fromFocusedInput: false) }

    private func startFromFocusedInput() {
        guard !active else { return }
        destination = .external
        prepare(fromFocusedInput: true)
    }

    private func prepare(fromFocusedInput: Bool) {
        guard !active else { return }
        cancelPending()
        refreshPermission()
        if !isPractice {
            guard shortcutError == nil else { return }
            guard trusted else {
                status = "Aktifkan Ketik di \(permissionSection), lalu klik Cek izin. Jika sudah aktif, hapus entri lama dan tambahkan Ketik.app yang baru."
                if !fromFocusedInput { openPermission() } else { NSSound.beep() }
                return
            }
        }
        layout = nil
        strokes = [:]
        armedPID = nil
        targetName = ""
        if fromFocusedInput {
            guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ownPID else {
                status = "Fokuskan input di aplikasi tujuan sebelum menekan ⌘⌥Return."; NSSound.beep(); return
            }
            armedPID = app.processIdentifier
            targetName = app.localizedName ?? "aplikasi tujuan"
        }
        let keyboardLayout: NativeKeyboardLayout?
        do { keyboardLayout = isPractice ? nil : try NativeKeyboardLayout.current() }
        catch { status = error.localizedDescription; return }
        let sample = "Latihan singkat. Ritme berubah, lalu jeda.\n\nCoba fokus dan lanjutkan."
        let source = isPractice ? String((text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? sample : text).prefix(600)) : text
        let speed = wordsPerMinute
        let adaptive = adaptiveTempo
        let returnEnabled = sendReturn
        let typoRange = typoAmount.range
        let pausesEnabled = naturalPauses
        let token = UUID()
        generation = token
        isPreparing = true
        status = "Menyiapkan ritme…"
        practiceText = ""
        practiceMatchesSource = nil
        liveWPM = nil
        remainingSeconds = 0
        metrics = TypingMetrics()
        actionIndex = 0
        correctionBalance = 0
        plannedTypos = 0
        let task = Task.detached(priority: .userInitiated) {
            try PreparedTyping(text: source, sendReturn: returnEnabled, speed: speed, adaptive: adaptive, layout: keyboardLayout, typoRange: typoRange, naturalPauses: pausesEnabled)
        }
        preparation = task
        Task { [weak self] in
            do {
                let prepared = try await task.value
                guard let self, self.generation == token else { return }
                self.preparation = nil
                self.isPreparing = false
                self.session = prepared.session
                self.actions = prepared.actions
                self.plannedTypos = prepared.typoCount
                self.remaining = prepared.remaining
                self.layout = keyboardLayout
                self.strokes = prepared.strokes
                self.remainingSeconds = prepared.remaining.first ?? 0
                self.countdown(seconds: self.isPractice ? 1 : fromFocusedInput ? 3 : 5)
            } catch {
                guard let self, self.generation == token else { return }
                self.isPreparing = false
                self.preparation = nil
                self.status = error is CancellationError ? "Persiapan dibatalkan." : error.localizedDescription
            }
        }
    }

    private func schedule(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
        pending?.cancel()
        let item = DispatchWorkItem { MainActor.assumeIsolated { action() } }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: item)
    }

    private func countdown(seconds: Int) {
        secondsLeft = seconds
        remainingSeconds = (actionIndex < remaining.count ? remaining[actionIndex] : 0) + Double(secondsLeft)
        status = isPractice ? "Latihan dimulai…" : targetName.isEmpty
            ? "Klik input tujuan. Mulai dalam \(secondsLeft) detik…"
            : "Fokuskan input semula di \(targetName). Mulai dalam \(secondsLeft) detik…"
        countdownTick()
    }

    private func countdownTick() {
        schedule(1) { [weak self] in
            guard let self, self.session.phase == .countdown else { return }
            self.secondsLeft -= 1
            self.remainingSeconds = (self.actionIndex < self.remaining.count ? self.remaining[self.actionIndex] : 0) + Double(self.secondsLeft)
            if self.secondsLeft > 0 {
                self.status = "\(self.targetName.isEmpty ? "Klik input tujuan" : "Kembali ke input semula di " + self.targetName). Mulai dalam \(self.secondsLeft) detik…"
                self.countdownTick()
            } else { self.begin() }
        }
    }

    private func begin() {
        if isPractice {
            session.beginPractice()
        } else {
            let app = NSWorkspace.shared.frontmostApplication
            if let armedPID, app?.processIdentifier != armedPID {
                session.pause(); status = "Aplikasi berubah sebelum mulai. Kembali ke \(targetName), lalu ⌘⌥P."; return
            }
            guard let pid = app?.processIdentifier, pid != ownPID else {
                session.pause(); status = "Fokuskan input di aplikasi lain, lalu tekan ⌘⌥P."; return
            }
            guard session.begin(frontmostPID: pid, ownPID: ownPID) else {
                status = "Kembali ke aplikasi tujuan semula, lalu ⌘⌥P."; return
            }
            targetName = app?.localizedName ?? "aplikasi tujuan"
        }
        metrics.resume(at: now)
        startStatsTimer()
        status = isPractice ? "Latihan ritme lokal berjalan…" : "Mengetik di \(targetName) · layout \(layout?.name ?? "keyboard")"
        typeNext()
    }

    private func checkActivation() {
        refreshPermission()
        guard !isPractice, session.phase == .running else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != session.targetPID {
            pause("Dijeda: aplikasi berubah. Kembali ke input semula di \(targetName), lalu ⌘⌥P.")
        }
    }

    private func typeNext() {
        guard session.phase == .running else { return }
        if isPractice { emitNext(); return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == session.targetPID else {
            pause("Dijeda: aplikasi berubah. Kembali ke input semula di \(targetName), lalu ⌘⌥P."); return
        }
        guard AXIsProcessTrusted() else {
            trusted = false; pause("Izin Accessibility berubah. Aktifkan kembali sebelum melanjutkan."); return
        }
        guard layout?.isCurrent == true else {
            pause("Dijeda: layout keyboard berubah. Pilih kembali \(layout?.name ?? "layout semula"), atau Stop lalu Mulai untuk memetakan ulang."); return
        }
        emitNext()
    }

    private func emitNext() {
        guard session.phase == .running, actionIndex < actions.count else { return }
        let action = actions[actionIndex]
        if !isPractice {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == session.targetPID else {
                pause("Dijeda: aplikasi berubah."); return
            }
            let modifiers = CGEventSource.flagsState(.combinedSessionState)
            if modifiers.contains(.maskAlphaShift) {
                pause("Dijeda: Caps Lock aktif. Matikan Caps Lock, lalu ⌘⌥P."); return
            }
            if !modifiers.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty {
                pause("Dijeda: tombol modifier ditekan. Lepaskan tombol, lalu ⌘⌥P."); return
            }
            let stroke: NativeStroke?
            switch action.key {
            case let .character(character): stroke = strokes[character]
            case .backspace: stroke = NativeStroke(keyCode: 51, modifiers: 0, output: "")
            }
            guard let source = eventSource, let layout, let stroke else {
                pause("Pemetaan keyboard tidak tersedia. Pilih Stop lalu Mulai."); return
            }
            do {
                let events = try stroke.events(source: source, keyboardType: layout.keyboardType)
                releaseKey = { NativeStroke.post(events.up) }
                NativeStroke.post(events.down)
            } catch { pause(error.localizedDescription); return }
        } else {
            switch action.key {
            case let .character(character): practiceText.append(character)
            case .backspace: if !practiceText.isEmpty { practiceText.removeLast() }
            }
        }
        correctionBalance += action.correctionDelta
        actionIndex += 1
        let timing = action.timing
        if action.commitsCharacter {
            metrics.record(at: now)
            session.didSendCharacter()
        }
        status = isPractice ? "Latihan ritme lokal berjalan…" : "Mengetik di \(targetName) · layout \(layout?.name ?? "keyboard")"
        nextKeyTime = now + timing.interval
        let token = generation
        schedule(timing.hold) { [weak self] in
            guard let self, self.generation == token else { return }
            self.releaseKey?(); self.releaseKey = nil
            if self.actionIndex == self.actions.count { self.finish() }
            else if self.session.phase == .running {
                if action.readingPause > 0 { self.status = "Jeda alami · sekitar \(Int(action.readingPause.rounded())) detik…" }
                self.schedule(max(0.005, self.nextKeyTime - self.now)) { [weak self] in self?.typeNext() }
            }
        }
    }

    private func startStatsTimer() {
        statsTimer?.invalidate()
        statsTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateStats() }
        }
        updateStats()
    }

    private func updateStats() {
        liveWPM = metrics.liveWPM(at: now)
        if session.phase == .finished { remainingSeconds = 0 }
        else if actionIndex < remaining.count {
            remainingSeconds = remaining[actionIndex] + max(0, nextKeyTime - now)
        }
    }

    private func finish() {
        session.finishSending()
        metrics.pause(at: now)
        statsTimer?.invalidate(); statsTimer = nil
        updateStats()
        if isPractice {
            practiceMatchesSource = practiceText.utf16.elementsEqual(String(session.characters).utf16)
            status = practiceMatchesSource == true ? "Latihan selesai. Hasil cocok dengan teks sumber." : "Latihan selesai. Hasil berbeda dari sumber."
        } else { status = "Selesai mengirim \(session.index) karakter. Periksa hasil di aplikasi tujuan." }
    }

    private func cancelPending() {
        pending?.cancel(); pending = nil
        releaseKey?(); releaseKey = nil
    }

    func pause(_ message: String) {
        guard session.phase == .running || session.phase == .countdown else { return }
        cancelPending()
        if session.phase == .running && session.index == session.characters.count { finish(); return }
        metrics.pause(at: now)
        statsTimer?.invalidate(); statsTimer = nil
        session.pause()
        updateStats()
        status = message
    }

    func togglePause() {
        guard !isPreparing else { return }
        switch session.phase {
        case .countdown, .running: pause("Dijeda. \(isPractice ? "Pilih Lanjut untuk meneruskan latihan." : "Kembali ke input semula, lalu tekan ⌘⌥P.")")
        case .paused:
            refreshPermission()
            guard isPractice || trusted else { status = "Aktifkan izin Accessibility sebelum melanjutkan."; return }
            session.armResume()
            countdown(seconds: isPractice ? 1 : 3)
        default: break
        }
    }

    func stop() {
        guard active || releaseKey != nil else { return }
        generation = UUID()
        preparation?.cancel(); preparation = nil
        isPreparing = false
        cancelPending()
        metrics.pause(at: now)
        statsTimer?.invalidate(); statsTimer = nil
        layout = nil
        strokes = [:]
        armedPID = nil
        session.stop()
        updateStats()
        status = correctionBalance > 0
            ? "Dihentikan saat koreksi belum selesai. Periksa ujung teks; tidak ada Backspace tambahan setelah Stop."
            : "Dihentikan setelah \(session.index) karakter. Mulai akan mengetik ulang dari awal."
    }
}
