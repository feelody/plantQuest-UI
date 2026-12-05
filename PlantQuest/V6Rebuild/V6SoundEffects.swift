import AVFoundation
import SwiftUI
import UIKit

@MainActor
final class V6SoundEffects {
    static let shared = V6SoundEffects()
    private let defaults: UserDefaults
    private var players: [V6SoundCue:AVAudioPlayer] = [:]
    private var gate = V6SoundPlaybackGate()
    private var active = true
    private var recording = false
    private var interrupted = false
    private var sessionPrepared = false

    init(defaults:UserDefaults = .standard) { self.defaults = defaults }

    private var enabled: Bool {
        defaults.object(forKey:V6SoundPreferences.enabledKey) as? Bool ?? true
    }
    private var volume: Double {
        let value = defaults.object(forKey:V6SoundPreferences.volumeKey) as? Double ?? V6SoundPreferences.defaultVolume
        return value.isFinite ? min(1,max(0,value)) : V6SoundPreferences.defaultVolume
    }
    func warmUp() {
        guard active,enabled,!recording else { return }
        for cue in V6SoundCue.allCases where cue.isSpecialEvent && players[cue] == nil {
            guard let url = Bundle.main.url(forResource:cue.resource,withExtension:"wav",subdirectory:"Sounds")
                    ?? Bundle.main.url(forResource:cue.resource,withExtension:"wav") else { continue }
            if let player = try? AVAudioPlayer(contentsOf:url) {
                players[cue] = player
            }
        }
    }
    func play(_ cue:V6SoundCue) {
        guard gate.admit(cue,at:ProcessInfo.processInfo.systemUptime,enabled:enabled,volume:volume,
                         active:active,recording:recording,interrupted:interrupted,voiceOver:UIAccessibility.isVoiceOverRunning) else { return }
        do {
            if !sessionPrepared {
                // Ambient honors Ring/Silent and mixes with the person's music.
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient,mode:.default)
                try session.setActive(true);sessionPrepared = true
            }
            if players[cue] == nil { warmUp() }
            guard let player = players[cue] else { return }
            if cue.priority > 0 { players[.tap]?.stop() }
            let playing = players.filter { $0.value.isPlaying && $0.key != cue }
            if playing.count >= 2 {
                playing.min { $0.key.priority < $1.key.priority }?.value.stop()
            }
            player.currentTime = 0;player.volume = Float(volume) * cue.gain
            player.play()
        } catch {
            // Optional feedback must never interrupt or fail the user's action.
            sessionPrepared = false
        }
    }
    func stop() { for player in players.values { player.stop();player.currentTime = 0 } }
    func setActive(_ value:Bool) {
        active = value
        if !value {
            stop()
            if sessionPrepared && !recording { try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation) }
            sessionPrepared = false
        } else { warmUp() }
    }
    func suspendForRecording() {
        recording = true;stop();sessionPrepared = false
    }
    func resumeAfterRecording() { recording = false;sessionPrepared = false }
    func setInterrupted(_ value:Bool) {
        interrupted = value;sessionPrepared = false
        if value { stop() }
    }
    func resetAudioHardware() {
        stop();players.removeAll();sessionPrepared = false;interrupted = false
        warmUp()
    }
}

private struct V6InteractionSoundKey: EnvironmentKey {
    static let defaultValue: V6SoundCue? = nil
}
extension EnvironmentValues {
    var v6InteractionSound: V6SoundCue? {
        get { self[V6InteractionSoundKey.self] }
        set { self[V6InteractionSoundKey.self] = newValue }
    }
}

struct V6SoundLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(V6SoundPreferences.enabledKey) private var enabled = true
    @AppStorage(V6SoundPreferences.volumeKey) private var volume = V6SoundPreferences.defaultVolume
    func body(content:Content) -> some View {
        content
            .onAppear { V6SoundEffects.shared.setActive(scenePhase == .active) }
            .onChange(of:scenePhase) { _,phase in V6SoundEffects.shared.setActive(phase == .active) }
            .onChange(of:enabled) { _,value in
                if !value { V6SoundEffects.shared.stop() } else { V6SoundEffects.shared.warmUp() }
            }
            .onChange(of:volume) { _,_ in V6SoundEffects.shared.stop() }
            .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)) { notification in
                let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
                V6SoundEffects.shared.setInterrupted(type != AVAudioSession.InterruptionType.ended.rawValue)
            }
            .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.mediaServicesWereResetNotification)) { _ in
                V6SoundEffects.shared.resetAudioHardware()
            }
    }
}

struct V6SoundSettingsCard: View {
    @AppStorage(V6SoundPreferences.enabledKey) private var enabled = true
    @AppStorage(V6SoundPreferences.volumeKey) private var volume = V6SoundPreferences.defaultVolume
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Toggle(isOn:$enabled) {
                Label("事件音效",systemImage:"speaker.wave.2").font(.headline)
            }.tint(V6ProfileStyle.teal)
            Text("种植、照料、领奖或轻点种子伙伴和小鸟时会播放音效，跟随设备静音设置。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
            HStack(spacing:12) {
                Image(systemName:"speaker").accessibilityHidden(true)
                Slider(value:$volume,in:0...1,onEditingChanged:{ editing in
                    if !editing { V6SoundEffects.shared.play(.success) }
                }).accessibilityLabel("音效音量").accessibilityValue("\(Int(volume * 100))%")
                Image(systemName:"speaker.wave.2").accessibilityHidden(true)
            }.tint(V6ProfileStyle.teal).disabled(!enabled).opacity(enabled ? 1 : 0.4)
            Button {
                V6SoundEffects.shared.play(.success)
            } label: {
                Label("试听音效",systemImage:"play.fill").font(.subheadline.weight(.semibold))
                    .frame(minHeight:44).contentShape(Rectangle())
            }.disabled(!enabled || volume == 0).buttonStyle(V6PressFeedbackStyle())
                .environment(\.v6InteractionSound,nil)
        }.padding(20).foregroundStyle(V6ProfileStyle.ink)
            .background(.white,in:RoundedRectangle(cornerRadius:24))
            .overlay { RoundedRectangle(cornerRadius:24).stroke(V6ProfileStyle.line) }
    }
}

struct V6SoundSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                V6SoundSettingsCard().frame(maxWidth:500).padding(24).frame(maxWidth:.infinity)
            }.background(V6ProfileStyle.paper.ignoresSafeArea())
                .navigationTitle("音效设置").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
        }.tint(V6ProfileStyle.teal).presentationDetents([.medium,.large])
    }
}
