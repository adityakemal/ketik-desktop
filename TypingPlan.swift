import Foundation

enum TypoAmount: String, CaseIterable {
    case off = "0", light = "1–2", medium = "2–3", more = "3–4"
    var range: ClosedRange<Int> {
        switch self {
        case .off: return 0...0
        case .light: return 1...2
        case .medium: return 2...3
        case .more: return 3...4
        }
    }
}

enum TypingKey: Equatable, Sendable { case character(Character), backspace }

struct TypingAction: Sendable {
    let key: TypingKey
    let commitsCharacter: Bool
    let correctionDelta: Int
    let timing: KeystrokeTiming
    let readingPause: Double
}

struct TypingPlan: Sendable {
    let actions: [TypingAction]
    let typoCount: Int
    let readingPauseCount: Int

    static func isLetter(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return false }
        return (65...90).contains(scalar.value) || (97...122).contains(scalar.value)
    }

    // Physical letter positions, also used to derive neighbors for non-QWERTY layouts.
    static let keyRows: [[UInt16]] = [[12,13,14,15,17,16,32,34,31,35], [0,1,2,3,5,4,38,40,37], [6,7,8,9,11,45,46]]
    static func neighbors(keyCodes: [Character: UInt16]) -> [Character: [Character]] {
        var positions: [UInt16: (Double, Double)] = [:]
        for (row, codes) in keyRows.enumerated() {
            for (column, code) in codes.enumerated() { positions[code] = (Double(column) + [0, 0.25, 0.75][row], Double(row)) }
        }
        var result: [Character: [Character]] = [:]
        for (letter, code) in keyCodes where isLetter(letter) {
            guard let a = positions[code] else { continue }
            result[letter] = keyCodes.compactMap { other, otherCode in
                guard other != letter, isLetter(other), other.isUppercase == letter.isUppercase,
                      let b = positions[otherCode], hypot(a.0 - b.0, a.1 - b.1) <= 1.45 else { return nil }
                return other
            }.sorted { String($0) < String($1) }
        }
        return result
    }

    static var practiceNeighbors: [Character: [Character]] {
        var codes: [Character: UInt16] = [:]
        for (row, letters) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            for (column, letter) in letters.enumerated() {
                codes[letter] = keyRows[row][column]
                codes[Character(String(letter).uppercased())] = keyRows[row][column]
            }
        }
        return neighbors(keyCodes: codes)
    }

    init<R: RandomNumberGenerator>(characters: [Character], boundaries: [TypingBoundary], timings: [KeystrokeTiming],
                                   typoRange: ClosedRange<Int>, naturalPauses: Bool,
                                   neighbors: [Character: [Character]], using random: inout R) throws {
        precondition(characters.count == timings.count && characters.count == boundaries.count)
        let wanted = Int.random(in: typoRange, using: &random)
        var selected: [Range<Int>] = []
        var eligible = 0
        var index = 0
        // Reservoir sampling chooses at most four words without storing/shuffling the whole document.
        if wanted > 0 {
            while index < characters.count {
                if index.isMultiple(of: 1024) { try Task.checkCancellation() }
                guard Self.isLetter(characters[index]) else { index += 1; continue }
                let start = index
                while index < characters.count && Self.isLetter(characters[index]) {
                    if index.isMultiple(of: 1024) { try Task.checkCancellation() }
                    index += 1
                }
                let word = start..<index
                guard word.count >= 3,
                      !(neighbors[characters[start]] ?? []).isEmpty || !(neighbors[characters[index - 1]] ?? []).isEmpty
                        || characters[index - 2] != characters[index - 1] else { continue }
                eligible += 1
                if selected.count < wanted { selected.append(word) }
                else {
                    let slot = Int.random(in: 0..<eligible, using: &random)
                    if slot < wanted { selected[slot] = word }
                }
            }
        }
        // Each selected word gets one local correction: first/last neighbor, or swapped final letters.
        var replacements: [Int: (wrong: [Character], originals: Int)] = [:]
        for word in selected {
            var kinds: [Int] = []
            if !(neighbors[characters[word.lowerBound]] ?? []).isEmpty { kinds.append(0) }
            if !(neighbors[characters[word.upperBound - 1]] ?? []).isEmpty { kinds.append(1) }
            if characters[word.upperBound - 2] != characters[word.upperBound - 1] { kinds.append(2) }
            switch kinds.randomElement(using: &random)! {
            case 0:
                let start = word.lowerBound
                replacements[start] = ([neighbors[characters[start]]!.randomElement(using: &random)!], 1)
            case 1:
                let end = word.upperBound - 1
                replacements[end] = ([neighbors[characters[end]]!.randomElement(using: &random)!], 1)
            default:
                let start = word.upperBound - 2
                replacements[start] = ([characters[start + 1], characters[start]], 2)
            }
        }
        var actions: [TypingAction] = []
        actions.reserveCapacity(characters.count + selected.count * 4)
        var wordsLeft = Int.random(in: 5...12, using: &random)
        var pauses = 0
        func append(_ key: TypingKey, commits: Bool, delta: Int = 0, timing: KeystrokeTiming, pause: Double = 0) {
            actions.append(TypingAction(key: key, commitsCharacter: commits, correctionDelta: delta,
                                        timing: timing, readingPause: pause))
        }
        index = 0
        while index < characters.count {
            if index.isMultiple(of: 1024) { try Task.checkCancellation() }
            if let replacement = replacements[index] {
                for wrong in replacement.wrong {
                    let delay = Double.random(in: 0.16...0.30, using: &random)
                    append(.character(wrong), commits: false, delta: 1,
                           timing: KeystrokeTiming(interval: delay, hold: min(0.10, delay * 0.7), targetWPM: timings[index].targetWPM))
                }
                for _ in replacement.wrong {
                    let delay = Double.random(in: 0.09...0.16, using: &random)
                    append(.backspace, commits: false, delta: -1,
                           timing: KeystrokeTiming(interval: delay, hold: delay * 0.65, targetWPM: timings[index].targetWPM))
                }
                for offset in 0..<(replacement.originals - 1) {
                    append(.character(characters[index + offset]), commits: true, timing: timings[index + offset])
                }
                index += replacement.originals - 1
            }
            var pause = 0.0
            if naturalPauses, index < characters.count - 1, boundaries[index] != .none {
                wordsLeft -= 1
                if wordsLeft <= 0 || boundaries[index] == .paragraph {
                    pause = Double.random(in: 2...5, using: &random)
                    pauses += 1
                    wordsLeft = Int.random(in: 5...12, using: &random)
                }
            }
            let timing = timings[index]
            append(.character(characters[index]), commits: true,
                   timing: KeystrokeTiming(interval: timing.interval + pause, hold: timing.hold, targetWPM: timing.targetWPM), pause: pause)
            index += 1
        }
        self.actions = actions
        self.typoCount = selected.count
        self.readingPauseCount = pauses
    }
}
