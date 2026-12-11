import Foundation

enum TypingPhase: Equatable {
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

struct TypingSession {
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
        if index == characters.count { phase = .finished }
    }

    mutating func pause() {
        if phase == .running || phase == .countdown { phase = .paused }
    }

    mutating func stop() {
        phase = .idle
        targetPID = nil
    }
}

enum TypingBoundary { case none, word, clause, sentence, line, paragraph }

struct KeystrokeTiming: Equatable {
    /// Key-down to next key-down; zero for the final character.
    let interval: Double
    let hold: Double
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
                                               using random: inout R) -> [KeystrokeTiming] {
        guard !boundaries.isEmpty else { return [] }
        let base = secondsPerCharacter(at: wordsPerMinute)
        let transitionCount = boundaries.count - 1
        var weights: [Double] = []
        weights.reserveCapacity(transitionCount)
        var pace = 1.0
        var targetPace = 1.0
        var wordsUntilChange = Int.random(in: 3...8, using: &random)

        for boundary in boundaries.dropLast() {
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
        }

        // Reserve a minimum interval, then distribute the rest of the WPM budget proportionally.
        // This includes all automatic pauses and never introduces catch-up bursts after a pause.
        let minimumInterval = 0.045
        let available = Double(transitionCount) * (base - minimumInterval)
        let totalWeight = weights.reduce(0, +)
        var result: [KeystrokeTiming] = []
        result.reserveCapacity(boundaries.count)
        for index in boundaries.indices {
            let interval = index < transitionCount
                ? minimumInterval + available * weights[index] / totalWeight : 0
            let sampledHold = min(0.160, max(0.060, 0.110 * logNormal(sigma: 0.20, using: &random)))
            // Keep a release gap: fast settings shorten holds rather than accumulating held keys.
            let hold = interval > 0 ? min(sampledHold, interval * 0.8) : sampledHold
            result.append(KeystrokeTiming(interval: interval, hold: hold))
        }
        return result
    }

    private static func logNormal<R: RandomNumberGenerator>(sigma: Double, using random: inout R) -> Double {
        let u1 = Double.random(in: Double.leastNormalMagnitude..<1, using: &random)
        let u2 = Double.random(in: 0..<1, using: &random)
        let normal = sqrt(-2 * log(u1)) * cos(2 * Double.pi * u2)
        return exp(sigma * normal)
    }
}
