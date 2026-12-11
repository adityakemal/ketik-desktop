import AppKit
import Foundation

enum ControllerTestFailure: Error { case timeout(String) }

@main @MainActor
struct ControllerTests {
    static func wait(_ label: String, timeout: Double = 8, until predicate: @MainActor () -> Bool) async throws {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while !predicate() {
            if ProcessInfo.processInfo.systemUptime > deadline { throw ControllerTestFailure.timeout(label) }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    static func run() async throws {
        let model = TypingController()
        model.destination = .practice
        model.wordsPerMinute = 150
        model.adaptiveTempo = false
        model.sendReturn = true
        model.naturalPauses = false
        model.text = "Halo é 👋🏽!\n\nIni tes.\tSelesai."
        model.start()
        try await wait("first characters") { model.session.index >= 3 }
        model.togglePause()
        let count = model.session.index
        let output = model.practiceText
        try await Task.sleep(nanoseconds: 350_000_000)
        assert(model.session.phase == .paused && model.session.index == count && model.practiceText == output)
        model.togglePause()
        try await wait("resume and finish") { model.session.phase == .finished }
        assert(model.practiceMatchesSource == true)
        assert(model.practiceText == TypingSession.normalize(model.text, sendReturn: true))
        assert(model.remainingSeconds == 0 && !model.active && model.liveWPM != nil)

        model.adaptiveTempo = true
        model.text = "Stop harus menghentikan seluruh ketikan berikutnya."
        model.start()
        try await wait("restart") { model.session.index >= 2 && model.session.phase == .running }
        model.stop()
        let stopped = model.practiceText
        try await Task.sleep(nanoseconds: 300_000_000)
        assert(model.session.phase == .idle && model.practiceText == stopped)

        model.typoAmount = .more
        model.text = "jika burung sedang terbang"
        model.start()
        try await wait("a typo before correction", timeout: 10) {
            !model.practiceText.isEmpty && !model.practiceText.utf16.elementsEqual(String(model.session.characters.prefix(model.session.index)).utf16)
        }
        model.togglePause()
        let typoPaused = model.practiceText
        try await Task.sleep(nanoseconds: 200_000_000)
        assert(model.practiceText == typoPaused && model.session.phase == .paused)
        model.togglePause()
        try await wait("correction after pause", timeout: 15) { model.session.phase == .finished }
        assert(model.practiceMatchesSource == true && (3...4).contains(model.plannedTypos))
        model.text = "jika burung sedang terbang"
        model.start()
        try await wait("stop during typo", timeout: 10) {
            !model.practiceText.isEmpty && !model.practiceText.utf16.elementsEqual(String(model.session.characters.prefix(model.session.index)).utf16)
        }
        model.stop()
        let interrupted = model.practiceText
        try await Task.sleep(nanoseconds: 250_000_000)
        assert(model.practiceText == interrupted && model.status.contains("koreksi belum selesai"))
        model.typoAmount = .off
        model.text = ""
        model.start()
        try await wait("default practice sample") { model.session.index > 0 && model.session.phase == .running }
        model.stop()
        model.text = String(repeating: "Besar 👋🏽.\n", count: 50000)
        model.start()
        model.stop()
        try await Task.sleep(nanoseconds: 500_000_000)
        assert(!model.active && model.session.phase == .idle && !model.isPreparing)
        assert(TypingController.durationLabel(61) == "1:01")
        print("PASS: controller scheduler, exact preview output, pause/resume, stop, restart, sample, cancellation, ETA")
    }

    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        Task { @MainActor in
            do { try await run(); exit(0) }
            catch { print("FAIL controller: \(error)"); exit(1) }
        }
        NSApp.run()
    }
}
