import Foundation

// Emote sounds (3.0; Jamie, 2026-12-14; the art's README "Emote sound standard" and "Data
// delivery"): each emote has a short dry WAV that plays once with its animation on the
// pitch, from frame zero, while SOUND is on. The sound index and the WAVs are the site's,
// beside the catalog (`/art/emotes/sound-index.json`, `sounds/<id>.<hash>.wav`), never
// bundled. This file is the part with no audio: the index read strictly, the checks that
// decide a sound may play, the WAV read into samples, and the rules for how loud and over
// what (`EmoteSoundMix`). Anything that does not check out plays silent; the emote still
// shows.

/// One emote's sound as the index gives it, its address made whole.
public struct EmoteSound: Equatable, Sendable {
  public let id: String
  public let url: URL
  /// The WAV's SHA-256 (hex): a fetched file that does not match is never kept or played.
  public let sha256: String
  public let bytes: Int?
  public let ms: Int
  /// The animation this sound was timed to (the catalog emote's `revision`).
  public let animationRevision: String
}

/// The served sound index (`sound-index.json`, beside the catalog), read strictly: schema
/// 1, a mono 48 kHz 16-bit PCM WAV played once from 0 ms, and nothing else; an entry
/// without a whole address, SHA-256 or animation revision is left out. Nil for anything
/// this build cannot read, so every emote is silent.
public struct EmoteSoundIndex: Equatable, Sendable {
  public static let schema = 1
  /// The index is a few dozen KB.
  public static let maxBytes = 1 << 20
  /// The one format this build plays (the art's "Emote sound standard").
  public static let sampleRate = 48_000
  /// A sound is never longer than this, whatever the index says.
  public static let longestMs = 10_000

  public let url: URL
  /// Must be the catalog's `catalogRevision` for any of it to play.
  public let catalogRevision: String
  public let sounds: [String: EmoteSound]

  /// The index's address beside a catalog's.
  public static func beside(_ catalog: URL) -> URL {
    URL(string: "sound-index.json", relativeTo: catalog)!.absoluteURL
  }

  public static func read(_ data: Data, url: URL) -> EmoteSoundIndex? {
    guard data.count <= maxBytes, let text = String(data: data, encoding: .utf8) else { return nil }
    return read(text, url: url)
  }

  public static func read(_ text: String, url: URL) -> EmoteSoundIndex? {
    guard let json = try? JSONNode.parse(text), json.kind == .object, json["schemaVersion"]?.int == schema,
      json["format"]?.string == "wav", json["encoding"]?.string == "pcm_s16le",
      json["sampleRate"]?.int == sampleRate, json["channels"]?.int == 1, json["plays"]?.int == 1,
      json["offsetMs"]?.int == 0,
      let revision = json["catalogRevision"]?.string, !revision.isEmpty,
      let emotes = json["emotes"], emotes.kind == .object
    else { return nil }
    var sounds: [String: EmoteSound] = [:]
    for (id, e) in emotes.members {
      guard EmoteCatalog.isId(id), e.kind == .object, let url = EmoteCatalog.at(e["asset"]?.string, url),
        let sha = e["sha256"]?.string, sha.count == 64, sha.allSatisfy(\.isHexDigit),
        let anim = e["animationRevision"]?.string, !anim.isEmpty
      else { continue }
      let ms = e["durationMs"]?.double.flatMap { $0.isFinite && $0 > 0 ? Int(min($0, Double(longestMs))) : nil }
      sounds[id] = EmoteSound(
        id: id, url: url, sha256: sha.lowercased(), bytes: e["byteLength"]?.int.flatMap { $0 > 0 ? $0 : nil },
        ms: ms ?? EmoteTune.playMs, animationRevision: anim)
    }
    return EmoteSoundIndex(url: url, catalogRevision: revision, sounds: sounds)
  }

  /// An emote's sound, only when the index is this catalog's and the sound was made for
  /// this emote's animation; else none (it plays silent).
  public func sound(for e: Emote, in cat: EmoteCatalog) -> EmoteSound? {
    guard catalogRevision == cat.revision, cat.emote(e.id) == e, let s = sounds[e.id], let rev = e.revision,
      s.animationRevision == rev
    else { return nil }
    return s
  }
}

/// A WAV read into samples: only RIFF/WAVE, PCM, mono, 48 kHz, 16 bits, at most
/// `EmoteSoundIndex.longestMs`; anything else is nil (silent).
public enum EmoteWav {
  public static func samples(_ data: Data) -> [Float]? {
    let b = [UInt8](data)
    guard b.count >= 12, b[0..<4] == [0x52, 0x49, 0x46, 0x46], b[8..<12] == [0x57, 0x41, 0x56, 0x45] else { return nil }
    func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
    func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
    var at = 12
    var format = false
    while at + 8 <= b.count {
      let size = u32(at + 4)
      let body = at + 8
      guard body + size <= b.count else { return nil }
      switch String(bytes: b[at..<at + 4], encoding: .ascii) {
      case "fmt ":
        guard size >= 16, u16(body) == 1, u16(body + 2) == 1, u32(body + 4) == EmoteSoundIndex.sampleRate,
          u16(body + 14) == 16
        else { return nil }
        format = true
      case "data":
        guard format else { return nil }
        let count = size / 2
        guard count > 0, count <= EmoteSoundIndex.sampleRate * EmoteSoundIndex.longestMs / 1000 else { return nil }
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
          out[i] = Float(Int16(bitPattern: UInt16(u16(body + 2 * i)))) / 32768
        }
        return out
      default:
        break
      }
      at = body + size + (size & 1)
    }
    return nil
  }
}

/// How emote sounds share the pitch (Jamie, 2026-12-14): the seated players' (yours and
/// your opponents', near and far) at full volume; the crowd's (watchers') at half, and at
/// most one crowd sound at a time: one arriving while another sounds is skipped (its
/// animation still shows). A new emote at a player's place replaces that place's sound
/// with a 12 ms fade. Pure, so it is tested without audio.
public struct EmoteSoundMix: Sendable {
  public static let fadeMs = 12
  public static let playerGain: Float = 1
  public static let crowdGain: Float = 0.5

  public enum Step: Equatable, Sendable {
    /// Start it at this place at this gain (what sounds there fades out first).
    case play(EmotePlace, gain: Float)
    /// The crowd's sound is busy: this one stays silent.
    case skip
  }

  /// When each place's sound ends (ms).
  private var endsAt: [EmotePlace: Int] = [:]

  public init() {}

  /// An emote's sound is ready as its animation starts.
  public mutating func start(_ place: EmotePlace, ms: Int, now: Int) -> Step {
    if place == .crowd, let end = endsAt[.crowd], now < end { return .skip }
    endsAt[place] = now + max(0, ms)
    return .play(place, gain: place == .crowd ? Self.crowdGain : Self.playerGain)
  }

  /// A new emote took the place: true when the place's sound is to fade now. A player's
  /// place gives it up; the crowd's plays on (the newcomer's sound is the one skipped).
  public mutating func replaced(_ place: EmotePlace, now: Int) -> Bool {
    guard place != .crowd, let end = endsAt[place] else { return false }
    endsAt[place] = nil
    return now < end
  }

  /// Nothing sounds any more (emotes off, the match over, SOUND off).
  public mutating func stopAll() { endsAt = [:] }

  /// What sounds now (for the tests).
  public func sounding(now: Int) -> Set<EmotePlace> { Set(endsAt.filter { now < $0.value }.keys) }
}
