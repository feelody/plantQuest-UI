import Foundation

@main struct SoundChecks {
    static func main() {
        var checks = 0
        func check(_ value:Bool,_ message:String) {
            precondition(value,message);checks += 1
        }
        func admitted(_ cue:V6SoundCue = .harvest,enabled:Bool = true,volume:Double = 0.6,
                      active:Bool = true,recording:Bool = false,interrupted:Bool = false,voiceOver:Bool = false) -> Bool {
            var gate = V6SoundPlaybackGate()
            return gate.admit(cue,at:10,enabled:enabled,volume:volume,active:active,
                              recording:recording,interrupted:interrupted,voiceOver:voiceOver)
        }
        check(admitted(),"harvest event is audible")
        check(!admitted(enabled:false),"persistent mute suppresses effects")
        check(!admitted(volume:0),"zero volume is silent")
        check(!admitted(volume:.nan),"invalid volume cannot start playback")
        check(!admitted(active:false),"background work cannot start audio")
        check(!admitted(recording:true),"effects cannot contaminate speech recording")
        check(!admitted(interrupted:true),"phone/Siri interruption suppresses effects")
        check(!admitted(voiceOver:true),"effects do not compete with VoiceOver speech")
        for cue in V6SoundCue.allCases {
            check(admitted(cue) == cue.isSpecialEvent,"only special events are playable")
            check(cue.gain > 0 && cue.gain <= 0.65,"per-cue headroom stays bounded")
            if !cue.isSpecialEvent { continue }
            var gate = V6SoundPlaybackGate()
            func play(_ time:TimeInterval) -> Bool {
                gate.admit(cue,at:time,enabled:true,volume:1,active:true,recording:false,interrupted:false,voiceOver:false)
            }
            check(play(10),"first event admitted")
            check(!play(10 + cue.cooldown / 2),"same cue cannot rapidly stack")
            check(play(10 + cue.cooldown + 0.01),"throttle releases without a delayed replay")
        }
        var gate = V6SoundPlaybackGate()
        func play(_ cue:V6SoundCue,_ time:TimeInterval) -> Bool {
            gate.admit(cue,at:time,enabled:true,volume:0.6,active:true,recording:false,interrupted:false,voiceOver:false)
        }
        check(!play(.tap,10),"ordinary button press stays silent")
        check(play(.water,10.02),"successful care supersedes incidental tap")
        check(!play(.tap,10.11),"incidental tap cannot mask care sound")
        check(play(.reward,10.12),"reward has priority over care")
        check(!play(.open,10.18),"drawer cannot mask reward")
        check(!play(.tap,10.4),"ordinary input remains silent")
        check(!play(.page,10.41),"page navigation stays silent")
        check(!play(.open,10.42),"same-priority semantic events do not stack instantly")
        print("PASS: \(checks) sound policy checks; no playback or simulator")
    }
}
