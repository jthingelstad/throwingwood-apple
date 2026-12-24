import KubbPitch
import AVFAudio
import KubbRenderer
import Observation
import SwiftUI

@MainActor @Observable final class GameFeedback {
  var sound: Bool {
    didSet {
      UserDefaults.standard.set(sound, forKey: "pitch.sound")
      if sound { prepare() } else { audio?.suspend() }
    }
  }
  var haptics: Bool {
    didSet {
      UserDefaults.standard.set(haptics, forKey: "pitch.haptics")
      if haptics { prepare() } else { tactile.silence() }
    }
  }
  private var active = false
  var onPitch = false { didSet { if onPitch != oldValue { update() } } }
  private var audio: PitchAudio?
  private let tactile = PitchHaptics()

  init() {
    sound = UserDefaults.standard.object(forKey: "pitch.sound") as? Bool ?? true
    haptics = UserDefaults.standard.object(forKey: "pitch.haptics") as? Bool ?? true
  }

  func setActive(_ value: Bool) {
    active = value
    update()
  }

  private func update() {
    if active && onPitch {
      prepare()
    } else {
      audio?.suspend()
      tactile.silence()
    }
  }

  func prepare() {
    guard active, onPitch, sound || haptics else { return }
    let session = AVAudioSession.sharedInstance()
    do {
      if session.category != .ambient { try session.setCategory(.ambient) }
      try? session.setPreferredIOBufferDuration(0.0053)
      try session.setActive(true)
      if haptics { tactile.prepare() }
      if sound {
        if audio == nil { audio = try PitchAudio() }
        try audio?.start()
      }
    } catch {
      // The pitch remains playable while the audio session is unavailable.
    }
  }

  func attach(_ board: PitchSession) {
    board.onFeedback = { [weak self, weak board] cue in
      guard let self, active, onPitch else { return }
      // the scene's own sounds (SceneSounds), calm under Reduce Motion
      if sound, let s = cue.sound {
        audio?.play(s, scene: board?.scene.look, calm: UIAccessibility.isReduceMotionEnabled)
      }
      if haptics, let h = cue.haptic { tactile.play(h) }
    }
    board.cancelFeedback = { [weak self] in self?.silence() }
  }

  /// The Tournament's other pitches, quiet and far (NeighbourSounds): under SOUND only,
  /// never a haptic, and only while the pitch is on the screen with the app active.
  func neighbours(_ sounds: [NeighbourSound]) {
    guard active, onPitch, sound, !sounds.isEmpty else { return }
    for s in sounds { audio?.play(s) }
  }

  func silence() {
    audio?.silence()
    tactile.silence()
  }

  /// Emotes sound only while SOUND is on, the app active and the pitch on the screen
  /// (docs/FEEL.md "Emotes"); never a haptic.
  var emoteSound: Bool { active && onPitch && sound }

  /// An emote's sound (`PitchEmotes.soundOut`), on the pitch's own audio and session.
  func emote(_ cue: EmoteSoundCue) {
    if case .start = cue, !emoteSound { return }
    audio?.emote(cue)
  }
}

/// Sound and Haptics as rows that show their value, On or Off (the web's menu
/// row, which was once a SOUND: ON button that read as its own state), on the
/// Settings card: each a segmented bar.
struct FeedbackSettings: View {
  /// A Mac has nothing to tap the player with, so it is offered no Haptics switch.
  static let offersHaptics: Bool = {
    #if targetEnvironment(macCatalyst)
      false
    #else
      true
    #endif
  }()

  @Bindable var feedback: GameFeedback
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      FormRow(gameText("Sound")) { full in Segmented(onOff: gameText("Sound"), value: $feedback.sound, full: full) }
      if Self.offersHaptics {
        FormRow(gameText("Haptics")) { full in Segmented(onOff: gameText("Haptics"), value: $feedback.haptics, full: full) }
      }
    }
  }
}
