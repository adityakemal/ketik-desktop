import Foundation

enum TypingPhase: Equatable, Sendable {
    case idle, countdown, running, paused, finished
}

enum TypingError: LocalizedError {
    case empty, unsupportedCharacter

    var errorDescription: String? {
        switch self {
        case .empty: return "Isi teks terlebih dahulu."
        case .unsupportedCharacter:
            return "Ada gabungan karakter Unicode yang terlalu panjang. Sederhanakan karakter tersebut lalu coba lagi."
        }
    }
}

struct TypingSession: Sendable {
    private(set) var phase: TypingPhase = .idle
    private(set) var characters: [Character] = []
    private(set) var boundaries: [TypingBoundary] = []
    private(set) var index = 0
    private(set) var targetPID: Int32?

    var isActive: Bool { [.countdown, .running, .paused].contains(phase) }
    var nextCharacter: Character? { index < characters.count ? characters[index] : nil }

    mutating func prepare(_ text: String, sendReturn: Bool) throws {
        let normalized = Self.normalize(text, sendReturn: true)
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TypingError.empty
        }
        let prepared = Array(normalized)
        // Quartz supports at most 20 UTF-16 units per keyboard event.
        guard prepared.allSatisfy({ String($0).utf16.count <= 20 }) else {
            throw TypingError.unsupportedCharacter
        }
        boundaries = TypingRhythm.boundaries(in: prepared)
        characters = prepared.map { $0 == "\n" && !sendReturn ? " " : $0 }
        index = 0
        targetPID = nil
        phase = .countdown
    }

    static func normalize(_ text: String, sendReturn: Bool) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        // Tabs must never move focus; other control characters must never become shortcuts.
        let safeScalars = lines.unicodeScalars.filter {
            // Preserve format scalars such as the ZWJ used in emoji and complex scripts.
            $0 == "\n" || $0 == "\t" || ($0.value >= 0x20 && !(0x7F...0x9F).contains($0.value))
        }
        let safe = String(String.UnicodeScalarView(safeScalars))
            .replacingOccurrences(of: "\t", with: "    ")
        return sendReturn ? safe : safe.replacingOccurrences(of: "\n", with: " ")
    }

    mutating func armResume() {
        guard phase == .paused else { return }
        phase = .countdown
    }

    mutating func begin(frontmostPID: Int32?, ownPID: Int32) -> Bool {
        guard phase == .countdown else { return false }
        guard let pid = frontmostPID, pid != ownPID,
              targetPID == nil || targetPID == pid else {
            phase = .paused
            return false
        }
        targetPID = pid
        phase = .running
        return true
    }

    mutating func beginPractice() {
        guard phase == .countdown else { return }
        targetPID = nil
        phase = .running
    }

    mutating func checkTarget(_ frontmostPID: Int32?) -> Bool {
        guard phase == .running else { return false }
        guard frontmostPID == targetPID else {
            phase = .paused
            return false
        }
        return true
    }

    mutating func didSendCharacter() {
        guard phase == .running, index < characters.count else { return }
        index += 1
    }

    mutating func finishSending() {
        guard phase == .running, !characters.isEmpty, index == characters.count else { return }
        phase = .finished
    }

    mutating func pause() {
        if phase == .running || phase == .countdown { phase = .paused }
    }

    mutating func stop() {
        phase = .idle
        targetPID = nil
    }
}

enum TypingBoundary: Sendable { case none, word, clause, sentence, line, paragraph }

struct KeystrokeTiming: Equatable, Sendable {
    /// Key-down to next key-down; zero for the final character.
    let interval: Double
    let hold: Double
    let targetWPM: Double
}

struct TypingRhythm {
    static func secondsPerCharacter(at wordsPerMinute: Double) -> Double {
        let speed = wordsPerMinute.isFinite ? min(150, max(15, wordsPerMinute)) : 50
        return 60 / (speed * 5)
    }

    static func boundaries(in characters: [Character]) -> [TypingBoundary] {
        var result = Array(repeating: TypingBoundary.none, count: characters.count)
        var punctuation = TypingBoundary.word
        var newlines = 0
        var sawContent = false
        for index in characters.indices {
            let character = characters[index]
            if character.isWhitespace {
                if character == "\n" { newlines += 1 }
                continue
            }
            if index > 0, characters[index - 1].isWhitespace, sawContent {
                // Attach one pause to the end of a whitespace run, never to every space/Enter.
                result[index - 1] = newlines >= 2 ? .paragraph
                    : newlines == 1 ? (punctuation == .sentence ? .sentence : .line)
                    : punctuation
            }
            newlines = 0
            sawContent = true
            if ".!?。！？".contains(character) { punctuation = .sentence }
            else if ",;:，；：".contains(character) { punctuation = .clause }
            else if !"\"'”’»)]}".contains(character) { punctuation = .word }

            // Support adjacent sentences; periods in decimals, domains and emails stay fluent.
            if index + 1 < characters.count, "!?。！？".contains(character),
               !characters[index + 1].isWhitespace,
               !".!?。！？\"'”’»)]}".contains(characters[index + 1]) {
                result[index] = .sentence
            }
        }
        return result
    }

    static func plan<R: RandomNumberGenerator>(boundaries: [TypingBoundary], wordsPerMinute: Double,
                                               adaptive: Bool = false,
                                               using random: inout R) -> [KeystrokeTiming] {
        guard !boundaries.isEmpty else { return [] }
        let base = secondsPerCharacter(at: wordsPerMinute)
        let transitionCount = boundaries.count - 1
        var weights: [Double] = []
        weights.reserveCapacity(transitionCount)
        var pace = 1.0
        var targetPace = 1.0
        var wordsUntilChange = Int.random(in: 3...8, using: &random)
        let range = tempoRange(at: wordsPerMinute)
        var segmentTempo = adaptive ? Double.random(in: range, using: &random) : 60 / (base * 5)
        var segmentStart = 0
        var segmentWordsLeft = Int.random(in: 3...8, using: &random)
        var segments: [(Range<Int>, Double)] = []

        for (index, boundary) in boundaries.dropLast().enumerated() {
            if index.isMultiple(of: 1024), Task.isCancelled { return [] }
            // Mild phrase-level drift is a tuning heuristic, not a universal typing law.
            if boundary != .none {
                wordsUntilChange -= 1
                if wordsUntilChange <= 0 {
                    targetPace = Double.random(in: 0.85...1.15, using: &random)
                    wordsUntilChange = Int.random(in: 3...8, using: &random)
                }
                pace += (targetPace - pace) * 0.3
            }
            let fluent = min(2.4, max(0.35, logNormal(sigma: 0.30, using: &random)))
            let probability: Double
            let pauseRange: ClosedRange<Double>
            switch boundary {
            case .none:      (probability, pauseRange) = (0.008, 0.15...0.45)
            case .word:      (probability, pauseRange) = (0.24, 0.05...0.18)
            case .clause:    (probability, pauseRange) = (0.65, 0.15...0.45)
            case .sentence:  (probability, pauseRange) = (0.78, 0.4...1.2)
            case .line:      (probability, pauseRange) = (0.70, 0.35...0.8)
            case .paragraph: (probability, pauseRange) = (0.95, 1.0...3.0)
            }
            // These bounded fluent/hesitation components are an engineering approximation.
            let pause = Double.random(in: 0..<1, using: &random) < probability
                ? Double.random(in: pauseRange, using: &random) : 0
            weights.append(base * fluent * pace + pause)
            if boundary != .none { segmentWordsLeft -= 1 }
            if adaptive && (segmentWordsLeft <= 0 || index - segmentStart >= 95) {
                segments.append((segmentStart..<(index + 1), segmentTempo))
                segmentStart = index + 1
                segmentWordsLeft = Int.random(in: 3...8, using: &random)
                segmentTempo = min(range.upperBound, max(range.lowerBound,
                    segmentTempo * 0.4 + Double.random(in: range, using: &random) * 0.6))
            }
        }

        if segmentStart < transitionCount { segments.append((segmentStart..<transitionCount, segmentTempo)) }

        // Reserve a minimum interval, then distribute the rest of the WPM budget proportionally.
        // This includes all automatic pauses and never introduces catch-up bursts after a pause.
        let minimumInterval = 0.045
        var intervals = Array(repeating: 0.0, count: boundaries.count)
        var targets = Array(repeating: segmentTempo, count: boundaries.count)
        for (range, tempo) in segments {
            let available = Double(range.count) * (secondsPerCharacter(at: tempo) - minimumInterval)
            let totalWeight = weights[range].reduce(0, +)
            for index in range {
                intervals[index] = minimumInterval + available * weights[index] / totalWeight
                targets[index] = tempo
            }
        }
        var result: [KeystrokeTiming] = []
        result.reserveCapacity(boundaries.count)
        for index in boundaries.indices {
            if index.isMultiple(of: 1024), Task.isCancelled { return [] }
            let interval = intervals[index]
            let sampledHold = min(0.160, max(0.060, 0.110 * logNormal(sigma: 0.20, using: &random)))
            // Keep a release gap: fast settings shorten holds rather than accumulating held keys.
            let hold = interval > 0 ? min(sampledHold, interval * 0.8) : sampledHold
            result.append(KeystrokeTiming(interval: interval, hold: hold, targetWPM: targets[index]))
        }
        return result
    }

    static func tempoRange(at speed: Double) -> ClosedRange<Double> {
        let center = 60 / (secondsPerCharacter(at: speed) * 5)
        return max(15, center * 0.8)...min(150, center * 1.2)
    }

    private static func logNormal<R: RandomNumberGenerator>(sigma: Double, using random: inout R) -> Double {
        let u1 = Double.random(in: Double.leastNormalMagnitude..<1, using: &random)
        let u2 = Double.random(in: 0..<1, using: &random)
        let normal = sqrt(-2 * log(u1)) * cos(2 * Double.pi * u2)
        return exp(sigma * normal)
    }
}

/// Uses a monotonic clock supplied by the caller. Manual pauses and countdowns do not count.
struct TypingMetrics {
    private var resumedAt: Double?
    private var accumulated = 0.0
    private var firstKeyAt: Double?
    private var transitions: [Double] = []
    private var head = 0
    private(set) var sent = 0

    mutating func resume(at now: Double) {
        if resumedAt == nil { resumedAt = now }
    }

    func elapsed(at now: Double) -> Double {
        accumulated + (resumedAt.map { max(0, now - $0) } ?? 0)
    }

    mutating func pause(at now: Double) {
        accumulated = elapsed(at: now)
        resumedAt = nil
    }

    mutating func record(at now: Double) {
        let time = elapsed(at: now)
        sent += 1
        if firstKeyAt == nil { firstKeyAt = time }
        else { transitions.append(time) }
        while head < transitions.count, transitions[head] < time - 10 { head += 1 }
        if head > 128 { transitions.removeFirst(head); head = 0 }
    }

    func liveWPM(at now: Double) -> Double? {
        guard let first = firstKeyAt else { return nil }
        let time = elapsed(at: now)
        let duration = min(10, max(0, time - first))
        guard duration >= 1 else { return nil }
        let count = transitions[head...].reduce(0) { $0 + ($1 >= time - 10 ? 1 : 0) }
        return Double(count) * 12 / duration
    }
}
