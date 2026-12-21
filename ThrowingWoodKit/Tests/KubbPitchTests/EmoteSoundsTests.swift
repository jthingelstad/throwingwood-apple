import CryptoKit
import Foundation
import Testing

@testable import KubbPitch

/// Emote sounds (3.0; Jamie, 2026-12-14), the parts with no audio: the served sound index
/// read strictly (the art's README "Emote sound standard"), the checks that decide a sound
/// may play (the catalog's revision, the animation's, the SHA-256), the WAV read, the
/// store's fetch and cache, and how sounds share the pitch (`EmoteSoundMix`).
@Suite(.tags(.everyChange)) @MainActor struct EmoteSoundsTests {
  nonisolated static let site = EmoteFixture.url

  private func fixture(_ name: String, _ ext: String) throws -> Data {
    try Data(contentsOf: try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures")))
  }

  // MARK: The index

  @Test func theServedIndexIsReadWhole() throws {
    let url = EmoteSoundIndex.beside(Self.site)
    #expect(url == EmoteFixture.soundsURL)
    let index = try #require(EmoteSoundIndex.read(try fixture("emotes-sound-index", "json"), url: url))
    #expect(index.sounds.count == 72 && index.catalogRevision == "cbd4ef92f798")
    let crying = try #require(index.sounds["crying-baton"])
    #expect(crying.url.absoluteString == "http://127.0.0.1:4322/art/emotes/sounds/crying-baton.652d727a6af2.wav")
    #expect(crying.sha256 == "652d727a6af257deb0cd3165ec7229595fa59dfa80a7c2b3aaf33bfbc8f9adf0")
    #expect(crying.bytes == 240_044 && crying.ms == 2500 && crying.animationRevision == "bbb679553be6")

    // the WAV it names: the SHA-256 matches, and it reads as 2.5 s of mono 48 kHz
    let wav = try fixture("emote-crying-baton", "wav")
    #expect(SHA256.hash(data: wav).map { String(format: "%02x", $0) }.joined() == crying.sha256)
    let samples = try #require(EmoteWav.samples(wav))
    #expect(samples.count == 120_000 && samples.contains { $0 != 0 } && samples.allSatisfy { abs($0) <= 1 })

    // the catalog it was made for is a newer one than the fixture's: every emote silent
    let cat = try #require(EmoteCatalog.read(try fixture("emotes-catalog", "json"), url: Self.site))
    let e = try #require(cat.emote("crying-baton"))
    #expect(e.revision == "bbb679553be6", "the animation's revision is read")
    #expect(cat.revision != index.catalogRevision && index.sound(for: e, in: cat) == nil)
  }

  @Test func anIndexInAnotherFormatIsNone() {
    let wav = EmoteFixture.wav([1, 2, 3])
    let good = EmoteFixture.soundIndex(["ready"], wav: wav)
    #expect(EmoteSoundIndex.read(good, url: EmoteFixture.soundsURL)?.sounds.count == 1)
    // only `format` "wav" is asked of the head (the web's check); the WAV's own header
    // decides the rest (`EmoteWav`)
    #expect(EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready"], wav: wav, head: #""format":"mp3""#), url: EmoteFixture.soundsURL) == nil)
    #expect(EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready"], wav: wav, head: #""encoding":"pcm_s16le""#), url: EmoteFixture.soundsURL) == nil)
    #expect(EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready"], wav: wav, head: #""format":"wav""#), url: EmoteFixture.soundsURL) != nil)
    #expect(EmoteSoundIndex.read(good.replacingOccurrences(of: #""catalogRevision":"aaaaaaaaaaaa""#, with: #""catalogRevision":"""#), url: EmoteFixture.soundsURL) == nil)
    #expect(EmoteSoundIndex.read(good.replacingOccurrences(of: #""schemaVersion":1"#, with: #""schemaVersion":2"#), url: EmoteFixture.soundsURL) == nil)
    #expect(EmoteSoundIndex.read("{ broken", url: EmoteFixture.soundsURL) == nil)
    // an entry with no SHA-256, a path out of the folder, no animation revision or no size
    // is left out
    let bad = """
      {"schemaVersion":1,"catalogRevision":"aaaaaaaaaaaa","format":"wav","encoding":"pcm_s16le","sampleRate":48000,"channels":1,"plays":1,"offsetMs":0,
      "emotes":{"ready":{"asset":"sounds/ready.wav","animationRevision":"888888888888"},
      "my-bad":{"asset":"../x.wav","sha256":"\(String(repeating: "a", count: 64))","animationRevision":"555555555555"},
      "crown-tip":{"asset":"sounds/c.wav","sha256":"\(String(repeating: "a", count: 64))"},
      "heartwood":{"asset":"sounds/h.wav","sha256":"\(String(repeating: "a", count: 64))","animationRevision":"888888888888"},
      "close-one":{"asset":"sounds/c.wav","sha256":"\(String(repeating: "A", count: 64))","byteLength":10,"animationRevision":"777777777777"}}}
      """
    let index = EmoteSoundIndex.read(bad, url: EmoteFixture.soundsURL)
    #expect(index?.sounds.keys.sorted() == ["close-one"])
    #expect(index?.sounds["close-one"]?.sha256 == String(repeating: "a", count: 64))
  }

  @Test func aSoundPlaysOnlyForThisCatalogAndThisAnimation() throws {
    let cat = EmoteFixture.catalog()
    let wav = EmoteFixture.wav([1, 2, 3])
    let ready = try #require(cat.emote("ready"))
    let index = try #require(EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready", "my-bad"], wav: wav), url: EmoteFixture.soundsURL))
    #expect(index.sound(for: ready, in: cat)?.id == "ready")
    #expect(index.sound(for: cat.emote("crown-tip")!, in: cat) == nil, "none in the index")
    // another catalog revision: none
    let other = try #require(EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready"], wav: wav, revision: "bbbbbbbbbbbb"), url: EmoteFixture.soundsURL))
    #expect(other.sound(for: ready, in: cat) == nil)
    // made for another animation: none
    let moved = try #require(
      EmoteSoundIndex.read(EmoteFixture.soundIndex(["ready"], wav: wav, animation: ["ready": "0123456789ab"]), url: EmoteFixture.soundsURL))
    #expect(moved.sound(for: ready, in: cat) == nil)
    // an emote with no revision in its catalog row: none
    let bare = try #require(
      EmoteCatalog.read(EmoteFixture.json().replacingOccurrences(of: #","revision":"444444444444""#, with: ""), url: Self.site))
    #expect(bare.emote("ready")!.revision == nil)
    #expect(index.sound(for: bare.emote("ready")!, in: bare) == nil)
  }

  @Test func onlyAMonoFortyEightKilohertzSixteenBitWavReads() {
    #expect(EmoteWav.samples(EmoteFixture.wav([0, 16384, -32768, 32767])) == [0, 0.5, -1, 32767 / 32768])
    #expect(EmoteWav.samples(EmoteFixture.wav([1], rate: 44_100)) == nil)
    #expect(EmoteWav.samples(EmoteFixture.wav([1, 1], channels: 2)) == nil)
    #expect(EmoteWav.samples(EmoteFixture.wav([1], bits: 24)) == nil)
    #expect(EmoteWav.samples(EmoteFixture.wav([])) == nil)
    #expect(EmoteWav.samples(Data("not a wav".utf8)) == nil)
    // cut short: none
    let whole = EmoteFixture.wav([1, 2, 3, 4])
    #expect(EmoteWav.samples(whole.prefix(whole.count - 2)) == nil)
    // longer than 10 s: none
    #expect(EmoteWav.samples(EmoteFixture.wav([Int16](repeating: 1, count: 48_000 * 10 + 1))) == nil)
  }

  // MARK: The store

  private func temp() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "emote-sounds-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  @Test func aSoundIsCheckedFetchedOnceKeptAndPruned() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let art = dir.appending(path: "art")
    let site = EmotesTests.Site()
    let wav = EmoteFixture.wav([100, -100, 200])
    site.set(Self.site, Data(EmoteFixture.json().utf8))
    site.set(EmoteFixture.soundsURL, Data(EmoteFixture.soundIndex(["ready", "my-bad"], wav: wav).utf8))
    let store = EmoteStore(url: Self.site, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    let cat = try #require(await store.load())
    await store.soundsAsked()
    let index = try #require(store.sounds)
    let ready = try #require(cat.emote("ready"))
    let url = try #require(index.sound(for: ready, in: cat)?.url)

    // not in yet: none held (it plays silent); a wrong file is never kept
    #expect(store.heldSound(ready) == nil)
    site.set(url, Data("not it".utf8))
    #expect(await store.sound(ready) == nil && store.heldSound(ready) == nil)
    site.set(url, wav)
    #expect(await store.sound(ready) == wav)
    #expect(store.heldSamples(ready) == EmoteWav.samples(wav))
    #expect(store.heldSound(ready) == wav, "in memory: it plays from frame zero")
    let name = "sounds_ready.\(url.lastPathComponent.split(separator: ".")[1]).wav"
    #expect(FileManager.default.fileExists(atPath: art.appending(path: name).path), "kept by its address")
    // asked once: a kept sound is read from the device
    let asked = site.asked(url)
    let again = EmoteStore(url: Self.site, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    again.giveKept()
    #expect(again.sounds == index, "the index is kept for the next launch")
    #expect(await again.sound(ready) == wav && site.asked(url) == asked)

    // one with no sound in the index: none, nothing asked
    #expect(await store.sound(cat.emote("crown-tip")!) == nil)

    // a new catalog the index is not for: silent, though the file is in memory
    site.set(Self.site, Data(EmoteFixture.json(revision: "bbbbbbbbbbbb").utf8))
    _ = await store.load(again: true)
    await store.soundsAsked()
    #expect(store.heldSamples(store.catalog!.emote("ready")!) == nil)
    #expect(store.heldSound(store.catalog!.emote("ready")!) == nil)
    #expect(await store.sound(store.catalog!.emote("ready")!) == nil)
    // the index catches up; then one without this sound prunes its file
    site.set(EmoteFixture.soundsURL, Data(EmoteFixture.soundIndex(["ready"], wav: wav, revision: "bbbbbbbbbbbb").utf8))
    _ = await store.load(again: true)
    await store.soundsAsked()
    #expect(store.heldSound(store.catalog!.emote("ready")!) == wav)
    #expect(try FileManager.default.contentsOfDirectory(atPath: art.path).contains(name))
    site.set(EmoteFixture.soundsURL, Data(EmoteFixture.soundIndex(["my-bad"], wav: wav, revision: "bbbbbbbbbbbb").utf8))
    _ = await store.load(again: true)
    await store.soundsAsked()
    #expect(!(try FileManager.default.contentsOfDirectory(atPath: art.path)).contains(name))

    // an index the site cannot give keeps the last good one; the catalog still loads
    site.set(EmoteFixture.soundsURL, nil)
    site.set(Self.site, Data(EmoteFixture.json(revision: "cccccccccccc").utf8))
    #expect(await store.load(again: true)?.revision == "cccccccccccc")
    await store.soundsAsked()
    #expect(store.sounds?.catalogRevision == "bbbbbbbbbbbb")
  }

  @Test func aSlowSoundIndexNeverHoldsUpTheCatalog() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let json = Data(EmoteFixture.json().utf8)
    let index = Data(EmoteFixture.soundIndex(["ready"], wav: EmoteFixture.wav([1])).utf8)
    let gate = AsyncStream<Void>.makeStream()
    let store = EmoteStore(
      url: Self.site, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"),
      fetch: { url, _ in
        guard url == EmoteFixture.soundsURL else { return json }
        for await _ in gate.stream { break }
        return index
      })
    // the catalog is had (and the pictures with it) while the index is still out (Codex on #285)
    #expect(await store.load()?.revision == "aaaaaaaaaaaa")
    #expect(store.catalog != nil && store.sounds == nil)
    gate.continuation.yield()
    await store.soundsAsked()
    #expect(store.sounds?.sounds.keys.sorted() == ["ready"])
  }

  @Test func theQuickEightsSoundsAreFetchedAheadOnlyWithSound() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let site = EmotesTests.Site()
    let wav = EmoteFixture.wav([5, 6])
    site.set(Self.site, Data(EmoteFixture.json().utf8))
    site.set(EmoteFixture.soundsURL, Data(EmoteFixture.soundIndex(["ready"], wav: wav).utf8))
    let store = EmoteStore(url: Self.site, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    let cat = try #require(await store.load())
    await store.soundsAsked()
    let ready = try #require(cat.emote("ready"))
    let url = try #require(store.sounds?.sound(for: ready, in: cat)?.url)
    site.set(url, wav)
    store.prefetch(["ready"])
    try await Task.sleep(for: .milliseconds(80))
    #expect(site.asked(url) == 0, "SOUND off: no sound fetched")
    store.prefetch(["ready"], sounds: true)
    for _ in 0..<500 where store.heldSound(ready) == nil { try await Task.sleep(for: .milliseconds(2)) }
    #expect(store.heldSound(ready) == wav)
  }

  // MARK: Sharing the pitch

  @Test func playersAtFullTheCrowdAtHalfOneAtATime() {
    var mix = EmoteSoundMix()
    let s1 = mix.start(.near, ms: 2500, now: 0)
    #expect(s1 == .play(.near, gain: 1))
    let s2 = mix.start(.far, ms: 2500, now: 100)
    #expect(s2 == .play(.far, gain: 1))
    let s3 = mix.start(.crowd, ms: 2500, now: 200)
    #expect(s3 == .play(.crowd, gain: 0.5))
    #expect(mix.sounding(now: 300) == [.near, .far, .crowd])
    // a second crowd sound while one plays is skipped (its picture still shows)
    let s4 = mix.start(.crowd, ms: 2500, now: 1000)
    #expect(s4 == .skip)
    let s5 = mix.start(.crowd, ms: 2500, now: 2699)
    #expect(s5 == .skip)
    // once it has ended, the next plays
    let s6 = mix.start(.crowd, ms: 2500, now: 2700)
    #expect(s6 == .play(.crowd, gain: 0.5))
    // a player's place takes the newer one at once
    let s7 = mix.start(.near, ms: 2500, now: 1200)
    #expect(s7 == .play(.near, gain: 1))
  }

  @Test func aNewEmoteAtAPlayersPlaceFadesItsSoundTheCrowdsPlaysOn() {
    var mix = EmoteSoundMix()
    _ = mix.start(.far, ms: 2500, now: 0)
    _ = mix.start(.crowd, ms: 2500, now: 0)
    let s8 = mix.replaced(.far, now: 500)
    #expect(s8, "the far sound fades as the newer emote takes the place")
    let s11 = mix.replaced(.far, now: 600)
    #expect(!s11, "nothing left to fade")
    let s12 = mix.replaced(.crowd, now: 500)
    #expect(!s12, "the crowd's keeps playing")
    let s9 = mix.start(.crowd, ms: 2500, now: 600)
    #expect(s9 == .skip)
    // ended already: no fade
    _ = mix.start(.near, ms: 2500, now: 0)
    let s13 = mix.replaced(.near, now: 2500)
    #expect(!s13)
    #expect(EmoteSoundMix.fadeMs == 12)
    mix.stopAll()
    #expect(mix.sounding(now: 700).isEmpty)
    let s10 = mix.start(.crowd, ms: 2500, now: 700)
    #expect(s10 == .play(.crowd, gain: 0.5))
  }
}
