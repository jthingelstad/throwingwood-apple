import Foundation
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// Emote sounds on a pitch (3.0; Jamie, 2026-12-14; docs/FEEL.md "Emotes"): a sound starts
// with its animation's first frame, once, only while SOUND is on and only when it is in
// memory already and checks out; the players' at full, the crowd's at half and one at a
// time; a newer emote at a player's place fades the older sound over 12 ms; the lists
// (the picker, Collection, Shop, Most used) never sound. And the mix itself, sample by
// sample, without audio hardware.

@MainActor private final class Cues {
  var all: [EmoteSoundCue] = []
  var starts: [(EmotePlace, Float, Int)] {
    all.compactMap {
      if case .start(let s, let p, let g) = $0 { return (p, g, s.count) }
      return nil
    }
  }
  var fades: [EmotePlace] {
    all.compactMap {
      if case .fade(let p) = $0 { return p }
      return nil
    }
  }
  var stops: Int { all.filter { if case .stopAll = $0 { true } else { false } }.count }
}

@Suite(.tags(.everyChange)) @MainActor struct EmoteSoundTests {
  static let samples: [Int16] = (0..<4800).map { Int16(($0 % 100) * 100) }  // 0.1 s

  /// Emotes on (no pitch: places are shown directly), the fixture catalog and an index
  /// with sounds for `ids`, each WAV `samples` long; the sounds `held` already in memory.
  private func emotes(ids: [String] = ["ready", "my-bad", "crown-tip"], held: [String] = ["ready", "my-bad", "crown-tip"])
    async throws -> (PitchEmotes, Cues, EmotesSite)
  {
    let site = EmotesSite()
    let wav = EmoteFixture.wav(Self.samples)
    site.set(EmoteFixture.url, Data(EmoteFixture.json().utf8))
    site.set(EmoteFixture.soundsURL, Data(EmoteFixture.soundIndex(ids, wav: wav).utf8))
    let dir = FileManager.default.temporaryDirectory.appending(path: "emote-sound-\(UUID().uuidString)")
    let store = EmoteStore(
      url: EmoteFixture.url, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    let cat = try #require(await store.load())
    await store.soundsAsked()
    for id in ids {
      let s = try #require(store.sounds?.sound(for: cat.emote(id)!, in: cat))
      site.set(s.url, wav)
    }
    for id in held { _ = await store.sound(try #require(cat.emote(id))) }
    let e = PitchEmotes()
    e.store = store
    e.turn(true)
    let cues = Cues()
    e.soundOn = { true }
    e.soundOut = { cues.all.append($0) }
    return (e, cues, site)
  }

  @discardableResult private func play(_ e: PitchEmotes, _ place: EmotePlace, _ id: String, now: Int) -> Int {
    e.show(place, id, tag: nil, now: now)
    let serial = e.places[place]!.serial
    e.animated(place, serial: serial, now: now)
    return serial
  }

  @Test func aSoundStartsWithItsAnimationOnceAtFullForPlayersHalfForTheCrowd() async throws {
    let (e, cues, _) = try await emotes()
    // shown, not yet animating: nothing yet (it starts from frame zero)
    e.show(.near, "ready", tag: nil, now: 0)
    #expect(cues.starts.isEmpty)
    let serial = e.places[.near]!.serial
    e.animated(.near, serial: serial, now: 50)
    let ready = try #require(e.store.catalog?.emote("ready"))
    try #require(cues.starts.count == 1, "its samples held: \(e.store.heldSamples(ready) != nil)")
    #expect(cues.starts[0].0 == .near && cues.starts[0].1 == 1)
    #expect(cues.starts[0].2 == Self.samples.count, "the whole WAV, from its first sample")
    // once: the view's task run again does not start it again
    e.animated(.near, serial: serial, now: 60)
    #expect(cues.starts.count == 1)
    play(e, .far, "my-bad", now: 100)
    play(e, .crowd, "crown-tip", now: 100)
    #expect(cues.starts.map(\.0) == [.near, .far, .crowd])
    #expect(cues.starts.map(\.1) == [1, 1, 0.5])
  }

  @Test func theOldestDecodedSoundsGoPastTheLimit() {
    var held = HeldSamples(limit: 32)  // eight samples
    held.hold([1, 1, 1, 1], for: "a")
    held.hold([2, 2, 2, 2], for: "b")
    held.hold([3, 3, 3, 3], for: "a")
    #expect(held["a"] == [3, 3, 3, 3] && held["b"] != nil && held.bytes == 32, "held again: counted once")
    held.hold([4], for: "c")
    #expect(held["b"] == nil && held["a"] != nil && held["c"] == [4] && held.bytes == 20)
    held.hold(Array(repeating: 5, count: 9), for: "d")
    #expect(held["d"]?.count == 9 && held["a"] == nil && held["c"] == nil, "the newest stays, whatever its size")
  }

  @Test func underReduceMotionTheStillStartsIt() async throws {
    let (e, cues, _) = try await emotes()
    e.show(.far, "ready", tag: nil, now: 0)
    e.stillShown(.far, serial: e.places[.far]!.serial, now: 0)
    #expect(cues.starts.count == 1)
  }

  @Test func silentWhileSoundIsOff() async throws {
    let (e, cues, site) = try await emotes(held: [])
    @MainActor final class Sound { var on = false }
    let sound = Sound()
    e.soundOn = { sound.on }
    play(e, .near, "ready", now: 0)
    play(e, .crowd, "my-bad", now: 0)
    try await Task.sleep(for: .milliseconds(60))
    #expect(cues.starts.isEmpty)
    let cat = try #require(e.store.catalog)
    let url = try #require(e.store.sounds?.sound(for: cat.emote("ready")!, in: cat)?.url)
    #expect(site.asked(url) == 0, "nothing fetched with SOUND off")
    // on again: the next emote sounds (once it is in)
    sound.on = true
    e.show(.near, "ready", tag: nil, now: 3000)
    for _ in 0..<500 where e.store.heldSamples(try #require(cat.emote("ready"))) == nil {
      try await Task.sleep(for: .milliseconds(2))
    }
    e.animated(.near, serial: e.places[.near]!.serial, now: 3000)
    #expect(cues.starts.count == 1)
  }

  @Test func silentWhenNotInYetAndTheVisualNeverWaits() async throws {
    let (e, cues, site) = try await emotes(held: [])
    // the fetch starts with the emote, but the animation starts first: silent
    play(e, .near, "ready", now: 0)
    #expect(cues.starts.isEmpty)
    #expect(e.places[.near]?.until == 0 + e.places[.near]!.ms, "the picture runs its time regardless")
    // it is cached by its address for the next time
    let cat = try #require(e.store.catalog)
    let ready = try #require(cat.emote("ready"))
    for _ in 0..<500 where e.store.heldSamples(ready) == nil { try await Task.sleep(for: .milliseconds(2)) }
    let url = try #require(e.store.sounds?.sound(for: ready, in: cat)?.url)
    #expect(site.asked(url) == 1)
    // and silent for good when it fails its checks (a wrong file is never held)
    let myBad = try #require(cat.emote("my-bad"))
    site.set(try #require(e.store.sounds?.sound(for: myBad, in: cat)?.url), Data("wrong".utf8))
    e.show(.far, "my-bad", tag: nil, now: 100)
    try await Task.sleep(for: .milliseconds(60))
    e.animated(.far, serial: e.places[.far]!.serial, now: 160)
    #expect(cues.starts.isEmpty)
    // one with no sound in the index: silent
    play(e, .crowd, "heartwood", now: 200)
    #expect(cues.starts.isEmpty)
    // the next "ready" sounds
    play(e, .near, "ready", now: 3000)
    #expect(cues.starts.count == 1)
  }

  @Test func oneCrowdSoundAtATimeAndANewEmoteAtAPlayersPlaceFadesTheOld() async throws {
    let (e, cues, _) = try await emotes()
    play(e, .crowd, "ready", now: 0)
    // another watcher's while it plays: its picture shows, its sound is skipped, the first plays on
    let second = play(e, .crowd, "my-bad", now: 50)
    #expect(e.places[.crowd]?.serial == second && e.places[.crowd]?.id == "my-bad")
    #expect(cues.starts.count == 1 && cues.fades.isEmpty)
    // after it ends (0.1 s), the crowd may sound again
    play(e, .crowd, "crown-tip", now: 150)
    #expect(cues.starts.count == 2)
    // a newer emote at a player's place: the old sound fades as it arrives, the new starts
    play(e, .far, "ready", now: 1000)
    e.show(.far, "my-bad", tag: nil, now: 1050)
    #expect(cues.fades == [.far])
    e.animated(.far, serial: e.places[.far]!.serial, now: 1060)
    #expect(cues.starts.last?.0 == .far && cues.starts.count == 4)
  }

  @Test func turnedOffItFadesEverySound() async throws {
    let (e, cues, _) = try await emotes()
    play(e, .near, "ready", now: 0)
    e.turn(false)
    #expect(cues.stops == 1)
  }

  @Test func theListsAndTheReviewPicturesNeverSound() async throws {
    let (e, cues, _) = try await emotes()
    // the picker, Collection, Shop and Most used draw stills from the store: no sound
    _ = e.picker
    let cat = try #require(e.store.catalog)
    for id in EmoteFixture.free {
      let x = try #require(cat.emote(id))
      _ = await e.store.still(x)
      _ = cat.listShell(for: x)
    }
    e.store.prefetch(EmoteFixture.free, sounds: true)
    e.favSaved(MyEmotes(fav: ["ready"]))
    try await Task.sleep(for: .milliseconds(40))
    #expect(cues.all.isEmpty)
    // the review pictures' places are silent too
    let review = PitchEmotes()
    review.store = e.store
    review.soundOn = { true }
    review.soundOut = { cues.all.append($0) }
    review.review(mine: nil, playing: [(.near, "ready", nil)])
    review.animated(.near, serial: review.places[.near]!.serial, now: 0)
    #expect(cues.all.isEmpty)
  }

  // MARK: The mix, sample by sample

  private func render(_ v: inout EmoteVoices, _ n: Int) -> [Float] {
    var out = [Float](repeating: 9, count: n)
    out.withUnsafeMutableBufferPointer { v.render($0) }
    return out
  }

  @Test func theMixPlaysFromFrameZeroAtItsGainAndFadesIn12ms() {
    #expect(EmoteVoices.fadeFrames == 576)
    var v = EmoteVoices()
    let r1 = render(&v, 4)
    #expect(r1 == [0, 0, 0, 0], "silence written, not left")
    let ones = [Float](repeating: 1, count: 48_000)
    v.play(.start(ones, .near, gain: 1))
    v.play(.start(ones, .crowd, gain: 0.5))
    let r2 = render(&v, 2)
    #expect(r2 == [1.5, 1.5])
    // a newer one at the near place: the old fades over 576 samples under the new
    v.play(.start([Float](repeating: 0.25, count: 48_000), .near, gain: 1))
    let out = render(&v, 600)
    #expect(abs(out[0] - (0.25 + 0.5 + 1)) < 1e-6, "the old at full on the fade's first sample")
    #expect(abs(out[288] - (0.25 + 0.5 + 0.5)) < 1e-6, "halfway down at 6 ms")
    #expect(abs(out[576] - 0.75) < 1e-6 && abs(out[599] - 0.75) < 1e-6, "gone by 12 ms")
    #expect(out.indices.dropFirst().allSatisfy { out[$0] <= out[$0 - 1] + 1e-6 }, "no click: it only falls")
    // a fade alone, and every sound at once
    v.play(.fade(.crowd))
    _ = render(&v, 576)
    let r3 = render(&v, 1)
    #expect(r3 == [0.25])
    v.play(.stopAll)
    _ = render(&v, 576)
    let r4 = render(&v, 3)
    #expect(r4 == [0, 0, 0] && !v.sounding)
  }

  @Test func theMixEndsWithItsSoundAndClearsAtOnce() {
    var v = EmoteVoices()
    v.play(.start([0.5, 0.5, 0.5], .far, gain: 1))
    let r5 = render(&v, 5)
    #expect(r5 == [0.5, 0.5, 0.5, 0, 0])
    #expect(!v.sounding)
    v.play(.start([1, 1], .crowd, gain: 0.5))
    v.clear()
    let r6 = render(&v, 2)
    #expect(r6 == [0, 0])
    // the shared mixer the audio thread renders
    let m = EmoteMixer()
    m.play(.start([1, 1], .near, gain: 1))
    #expect(m.sounding)
    var out = [Float](repeating: 0, count: 3)
    out.withUnsafeMutableBufferPointer { m.render($0) }
    #expect(out == [1, 1, 0] && !m.sounding)
  }
}

/// A site that answers from a dictionary, counting the asks.
final class EmotesSite: @unchecked Sendable {
  private let lock = NSLock()
  private var answers: [String: Data] = [:]
  private var asks: [String: Int] = [:]
  func set(_ url: URL, _ data: Data?) { lock.withLock { answers[url.absoluteString] = data } }
  func asked(_ url: URL) -> Int { lock.withLock { asks[url.absoluteString] ?? 0 } }
  var fetch: EmoteStore.Fetch {
    { [self] url, max in
      try lock.withLock {
        asks[url.absoluteString, default: 0] += 1
        guard let d = answers[url.absoluteString], d.count <= max else { throw PitchError("network") }
        return d
      }
    }
  }
}
