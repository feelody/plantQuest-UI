import Foundation

nonisolated struct V6PhotoReplayState {
    var index = 0
    var playing = false

    static func canOpen(count: Int) -> Bool { count > 0 }
    static func canPlay(count: Int) -> Bool { count > 1 }

    mutating func toggle(count: Int) {
        guard Self.canPlay(count: count) else { playing = false; return }
        if !playing && index >= count - 1 { index = 0 }
        playing.toggle()
    }

    mutating func step(_ amount: Int, count: Int) {
        playing = false
        index = min(max(0, count - 1), max(0, index + amount))
    }

    mutating func advance(count: Int) {
        guard playing else { return }
        guard index < count - 1 else { playing = false; return }
        index += 1
    }
}
