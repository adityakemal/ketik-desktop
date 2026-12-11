import Foundation

struct PlanRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var n = state
        n = (n ^ (n >> 30)) &* 0xBF58476D1CE4E5B9
        n = (n ^ (n >> 27)) &* 0x94D049BB133111EB
        return n ^ (n >> 31)
    }
}

@main struct PlanTests {
    static func main() throws {
        let neighbors = TypingPlan.practiceNeighbors
        assert(neighbors["j"]!.contains("h") && neighbors["g"]!.contains("f"))
        let samples = ["jika burung sedang pergi membawa bekal pulang.", "aaa a bb zzz", "Akhir BURUNG sedang!\n\nParagraf kedua berisi banyak kata untuk membaca sambil berpikir.",
                       "é👋🏽 keluarga 👨‍👩‍👧‍👦 sedang e\u{301} mencoba.", "ABC", "  ", "", "https://example.com/abc?foo=123"]
        var sawFirst = false, sawLast = false, sawSwap = false, sawPause = false
        for seed in 0..<400 {
            for text in samples {
                var session = TypingSession()
                let chars: [Character]
                let boundaries: [TypingBoundary]
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { chars = Array(text); boundaries = TypingRhythm.boundaries(in: chars) }
                else { try session.prepare(text, sendReturn: true); chars = session.characters; boundaries = session.boundaries }
                var rng = PlanRandom(state: UInt64(seed))
                let timings = TypingRhythm.plan(boundaries: boundaries, wordsPerMinute: 150, using: &rng)
                let amount = TypoAmount.allCases[seed % 4]
                let plan = try TypingPlan(characters: chars, boundaries: boundaries, timings: timings,
                                          typoRange: amount.range, naturalPauses: seed % 2 == 0, neighbors: neighbors, using: &rng)
                assert(plan.typoCount <= amount.range.upperBound)
                if amount == .off { assert(plan.typoCount == 0 && !plan.actions.contains { $0.key == .backspace }) }
                var output = "SENTINEL:"
                var committed = 0
                var balance = 0
                var errors = 0
                for (index, action) in plan.actions.enumerated() {
                    let before = balance
                    switch action.key {
                    case let .character(char): output.append(char)
                    case .backspace:
                        assert(balance > 0 && output.count > "SENTINEL:".count + committed)
                        output.removeLast()
                    }
                    balance += action.correctionDelta
                    assert(balance >= 0 && balance <= 2)
                    if action.correctionDelta > 0 && before == 0 {
                        errors += 1
                        let lastIsLetter = committed > 0 && TypingPlan.isLetter(chars[committed - 1])
                        if !lastIsLetter { sawFirst = true } else { sawLast = true }
                    }
                    if balance == 2 { sawSwap = true }
                    if action.commitsCharacter { committed += 1 }
                    assert(action.timing.hold > 0 && action.timing.interval >= 0)
                    if index < plan.actions.count - 1 { assert(action.timing.hold < action.timing.interval) }
                    if action.readingPause > 0 {
                        sawPause = true
                        assert((2...5).contains(action.readingPause) && action.commitsCharacter)
                        assert(boundaries[committed - 1] != .none && committed < chars.count)
                    }
                    if balance == 0 { assert(output.utf16.elementsEqual(("SENTINEL:" + String(chars.prefix(committed))).utf16)) }
                }
                assert(errors == plan.typoCount && balance == 0 && committed == chars.count)
                assert(output.utf16.elementsEqual(("SENTINEL:" + String(chars)).utf16))
                assert(plan.actions.last?.readingPause ?? 0 == 0)
            }
        }
        assert(sawFirst && sawLast && sawSwap && sawPause)
        let chars = Array(String(repeating: "jika burung sedang terbang.\n\n", count: 4000))
        var rng = PlanRandom(state: 2026)
        let start = Date()
        let boundaries = TypingRhythm.boundaries(in: chars)
        let timings = TypingRhythm.plan(boundaries: boundaries, wordsPerMinute: 50, adaptive: true, using: &rng)
        let plan = try TypingPlan(characters: chars, boundaries: boundaries, timings: timings,
                                  typoRange: 3...4, naturalPauses: true, neighbors: neighbors, using: &rng)
        assert((3...4).contains(plan.typoCount) && plan.actions.count <= chars.count + 16)
        print("PERFORMANCE: \(chars.count) characters, \(plan.actions.count) actions, \(plan.typoCount) typos, \(plan.readingPauseCount) pauses in \(String(format: "%.3f", Date().timeIntervalSince(start))) s")
        print("PASS: 3200 randomized plans, exact UTF-16, protected existing text, first/last/swap repairs, counts/zero/short text, natural pauses, bounded overhead")
    }
}
