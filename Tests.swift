import Foundation

struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}

@main
struct CoreTests {
    static func main() throws {
        assert(TypingSession.normalize("a\r\nb\rc\nd\te\u{0}\u{1B}", sendReturn: false) == "a b c d    e")
        assert(TypingSession.normalize("a\r\nb\tc", sendReturn: true) == "a\nb    c")
        var session = TypingSession()
        do {
            try session.prepare(" \n\t", sendReturn: false)
            assertionFailure("Whitespace must not start a session")
        } catch TypingError.empty { }
        try session.prepare("Aé👨‍👩‍👧‍👦\nB", sendReturn: true)
        assert(session.characters.count == 5)
        assert(!session.begin(frontmostPID: 10, ownPID: 10))
        assert(session.phase == .paused && session.index == 0)
        session.armResume()
        assert(session.begin(frontmostPID: 20, ownPID: 10))
        assert(session.checkTarget(20))
        assert(session.nextCharacter == "A")
        session.didSendCharacter()
        assert(!session.checkTarget(30))
        assert(session.phase == .paused && session.index == 1)
        session.didSendCharacter()
        assert(session.index == 1)
        session.armResume()
        assert(!session.begin(frontmostPID: 30, ownPID: 10))
        assert(session.targetPID == 20)
        session.armResume()
        assert(session.begin(frontmostPID: 20, ownPID: 10))
        var remainder = ""
        while let character = session.nextCharacter {
            assert(session.checkTarget(20))
            remainder.append(character)
            session.didSendCharacter()
        }
        assert(remainder == "é👨‍👩‍👧‍👦\nB")
        assert(session.phase == .finished && session.index == 5)
        session.stop()
        assert(!session.isActive && session.targetPID == nil)
        try session.prepare("Ulang", sendReturn: false)
        assert(session.index == 0 && session.phase == .countdown)
        session.pause()
        assert(session.phase == .paused)
        session.stop()
        session.armResume()
        assert(session.phase == .idle)
        try session.prepare(String(repeating: "teks 👋🏽\n", count: 15000), sendReturn: false)
        assert(session.characters.count == 105000)
        assert(!session.begin(frontmostPID: nil, ownPID: 10))
        do {
            try session.prepare("a" + String(repeating: "\u{0301}", count: 25), sendReturn: false)
            assertionFailure("Oversized grapheme must be rejected without splitting it")
        } catch TypingError.unsupportedCharacter { }
        try testRhythm()
        print("PASS: normalization, Unicode, long text, target locking, pause/resume, stop/restart, natural rhythm")
    }

    static func testRhythm() throws {
        func boundaries(_ text: String) -> [TypingBoundary] {
            TypingRhythm.boundaries(in: Array(text))
        }
        assert(boundaries("a b")[1] == .word)
        assert(boundaries("a, b")[2] == .clause)
        assert(boundaries("a. b")[2] == .sentence)
        assert(boundaries("a!\" b")[3] == .sentence)
        assert(boundaries("a!b")[1] == .sentence)
        assert(boundaries("a\nb")[1] == .line)
        assert(boundaries("a\n \nb")[3] == .paragraph)
        assert(boundaries("a\n \nb").filter { $0 == .paragraph }.count == 1)
        assert(boundaries("3.14 a.com me@example.com").allSatisfy { $0 == .none || $0 == .word })
        assert(boundaries("a    b").filter { $0 != .none }.count == 1)
        assert(boundaries("   a").allSatisfy { $0 == .none })
        var session = TypingSession()
        try session.prepare("Satu.\n\nDua", sendReturn: false)
        assert(String(session.characters) == "Satu.  Dua")
        assert(session.boundaries[6] == .paragraph)
        try session.prepare("a\n\u{0301}b", sendReturn: false)
        assert(String(session.characters) == "a \u{0301}b")
        assert(session.boundaries.count == session.characters.count)

        let prose = String(repeating: "Ini contoh teks yang disalin, dengan beberapa kata. Kalimat berikutnya cukup lancar!\n\nParagraf baru dimulai di sini.\nBaris berikutnya. ", count: 200)
        let kinds = boundaries(prose)
        for speed in [15.0, 50, 150] {
            var random = SeededRandom(state: 1234)
            let plan = TypingRhythm.plan(boundaries: kinds, wordsPerMinute: speed, using: &random)
            assert(plan.count == kinds.count)
            assert(plan.last?.interval == 0)
            let transitions = plan.dropLast()
            assert(transitions.allSatisfy { $0.interval.isFinite && $0.interval >= 0.045 && $0.hold > 0 && $0.hold < $0.interval && $0.hold <= 0.16 })
            let total = transitions.reduce(0) { $0 + $1.interval }
            let actualWPM = Double(transitions.count) / 5 / (total / 60)
            assert(abs(actualWPM - speed) < 0.0001, "Automatic pauses must fit the overall WPM target")
            if speed == 50 {
                let ordinary = zip(kinds, plan).filter { $0.0 == .none }.map { $0.1.interval }
                let sentence = zip(kinds, plan).filter { $0.0 == .sentence }.map { $0.1.interval }
                let paragraph = zip(kinds, plan).filter { $0.0 == .paragraph }.map { $0.1.interval }
                func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
                assert(mean(sentence) > mean(ordinary) * 1.8)
                assert(mean(paragraph) > mean(sentence) * 1.5)
                assert(sentence.contains { $0 < 0.35 } && sentence.contains { $0 > 0.5 }, "Sentence pauses must vary rather than always stop")
                assert((ordinary.max() ?? 0) > (ordinary.min() ?? 1) * 4)
                let averageHold = plan.map(\.hold).reduce(0, +) / Double(plan.count)
                assert(averageHold > 0.08 && averageHold < 0.14)
                var sameSeed = SeededRandom(state: 1234)
                assert(plan == TypingRhythm.plan(boundaries: kinds, wordsPerMinute: speed, using: &sameSeed))
                var differentSeed = SeededRandom(state: 9876)
                assert(plan != TypingRhythm.plan(boundaries: kinds, wordsPerMinute: speed, using: &differentSeed))
                let sorted = transitions.map(\.interval).sorted()
                print(String(format: "SIMULATION %.2f WPM, median %.0f ms, p95 %.0f ms, max %.0f ms, mean hold %.0f ms",
                             actualWPM, sorted[sorted.count / 2] * 1000, sorted[Int(Double(sorted.count) * 0.95)] * 1000,
                             sorted.last! * 1000, averageHold * 1000))
            }
        }
        var random = SeededRandom(state: 1)
        assert(TypingRhythm.plan(boundaries: [], wordsPerMinute: 50, using: &random).isEmpty)
        let single = TypingRhythm.plan(boundaries: [.none], wordsPerMinute: 50, using: &random)
        assert(single.count == 1 && single[0].interval == 0 && single[0].hold.isFinite)
        let long = TypingRhythm.plan(boundaries: Array(repeating: .none, count: 105000), wordsPerMinute: 150, using: &random)
        assert(long.count == 105000 && long.allSatisfy { $0.interval.isFinite && $0.hold.isFinite })
    }
}
