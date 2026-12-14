import Foundation
import KubbPitch
import Synchronization

/// What the pitch's emotes ask of the audio (`PitchEmotes.soundOut`): a sound to start at a
/// place, a place's sound to fade out, or every emote sound to fade out.
public enum EmoteSoundCue: Sendable {
  case start([Float], EmotePlace, gain: Float)
  case fade(EmotePlace)
  case stopAll
}

/// The emotes' three places mixed into one mono 48 kHz stream, sample by sample: each
/// place holds one sound; a new one there, or a fade, sends the old one down to silence
/// over 12 ms (576 samples) while the new one starts at its frame zero. Pure, so the fades
/// and gains are tested without audio hardware; `EmoteMixer` runs it on the render thread.
public struct EmoteVoices: Sendable {
  public static let fadeFrames = EmoteSoundMix.fadeMs * EmoteSoundIndex.sampleRate / 1000

  struct Voice: Sendable {
    var samples: [Float]
    var at = 0
    var gain: Float
    /// Frames left in its fade, nil while it plays at its gain.
    var fade: Int?
    var done: Bool { at >= samples.count || fade.map { $0 <= 0 } == true }
  }

  private var live: [Voice?] = Array(repeating: nil, count: EmotePlace.allCases.count)
  private var fading: [Voice] = []

  public init() {}

  private static func slot(_ place: EmotePlace) -> Int { EmotePlace.allCases.firstIndex(of: place)! }

  public mutating func play(_ cue: EmoteSoundCue) {
    // what has finished goes here, never on the render thread
    fading.removeAll(where: \.done)
    for i in live.indices where live[i]?.done == true { live[i] = nil }
    switch cue {
    case .start(let samples, let place, let gain):
      fade(place)
      live[Self.slot(place)] = Voice(samples: samples, gain: gain)
    case .fade(let place):
      fade(place)
    case .stopAll:
      for place in EmotePlace.allCases { fade(place) }
    }
  }

  private mutating func fade(_ place: EmotePlace) {
    guard var v = live[Self.slot(place)] else { return }
    live[Self.slot(place)] = nil
    guard !v.done else { return }
    v.fade = Self.fadeFrames
    fading.append(v)
  }

  /// Every sound dropped at once (the engine stopped).
  public mutating func clear() {
    live = Array(repeating: nil, count: live.count)
    fading = []
  }

  /// Something still sounds.
  public var sounding: Bool { live.contains { $0.map { !$0.done } ?? false } || fading.contains { !$0.done } }

  /// The next `out.count` samples (the render thread): written, not added.
  public mutating func render(_ out: UnsafeMutableBufferPointer<Float>) {
    let n = out.count
    for i in 0..<n { out[i] = 0 }
    for i in live.indices {
      guard var v = live[i], !v.done else { continue }
      Self.add(&v, into: out, frames: n)
      live[i] = v
    }
    for i in fading.indices where !fading[i].done {
      Self.add(&fading[i], into: out, frames: n)
    }
  }

  private static func add(_ v: inout Voice, into out: UnsafeMutableBufferPointer<Float>, frames n: Int) {
    let count = min(n, v.samples.count - v.at)
    v.samples.withUnsafeBufferPointer { s in
      for i in 0..<count {
        var g = v.gain
        if let left = v.fade {
          let k = left - i
          if k <= 0 { break }
          g *= Float(k) / Float(fadeFrames)
        }
        out[i] += s[v.at + i] * g
      }
    }
    v.at += count
    if let left = v.fade { v.fade = left - count }
  }
}

/// `EmoteVoices` shared between the main actor (cues) and the audio render thread.
public final class EmoteMixer: Sendable {
  private let state = Mutex(EmoteVoices())

  public init() {}

  public func play(_ cue: EmoteSoundCue) { state.withLock { $0.play(cue) } }
  public func clear() { state.withLock { $0.clear() } }
  public var sounding: Bool { state.withLock { $0.sounding } }
  public func render(_ out: UnsafeMutableBufferPointer<Float>) { state.withLock { $0.render(out) } }
}
