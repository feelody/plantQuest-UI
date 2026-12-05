import Foundation

@main struct PhotoReplayChecks {
    static func main() {
        var count = 0
        func check(_ value: Bool, _ message: String) { precondition(value, message); count += 1 }
        check(!V6PhotoReplayState.canOpen(count: 0), "empty archives cannot open a replay")
        check(V6PhotoReplayState.canOpen(count: 1), "the reported single-photo log must open")
        check(!V6PhotoReplayState.canPlay(count: 1), "single photo is a viewer, not a slideshow")
        check(V6PhotoReplayState.canPlay(count: 2), "two encounters can play")
        var state = V6PhotoReplayState()
        state.toggle(count: 1)
        check(!state.playing && state.index == 0, "single-image view remains stable")
        state.toggle(count: 3)
        state.advance(count: 3)
        check(state.playing && state.index == 1, "timer advances one encounter")
        state.step(-1, count: 3)
        state.advance(count: 3)
        check(!state.playing && state.index == 0, "manual stepping pauses an in-flight timer")
        state.step(10, count: 3)
        state.toggle(count: 3)
        check(state.playing && state.index == 0, "playing again from the last image restarts")
        state.advance(count: 3); state.advance(count: 3); state.advance(count: 3)
        check(!state.playing && state.index == 2, "end stops without indexing beyond the array")
        state.step(-20, count: 3)
        check(state.index == 0, "previous clamps to start")
        state.step(1, count: 0)
        check(state.index == 0 && !state.playing, "empty list cannot create negative selection")
        print("PASS: \(count) photo replay checks; actual playback state")
    }
}
