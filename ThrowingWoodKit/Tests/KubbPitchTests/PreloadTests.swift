import Foundation
import Testing

@testable import KubbPitch

/// The site's files kept on the device (3.1): the small JSON asked again only for a change
/// (`KeptFetch`), the emotes' art moved out of Caches, and the ready set brought in behind
/// the opening with the rest on Wi-Fi (`GamePreload`, the web's src/net/preload.js).
@Suite @MainActor struct PreloadTests {
  private func temp() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "preload-test-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  // MARK: KeptFetch

  @Test func aFileIsKeptWithItsTagAndA304AnswersFromIt() throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let kept = KeptFetch(folder: dir)
    let url = URL(string: "http://127.0.0.1:4322/versions.json")!
    #expect(kept.request(url).value(forHTTPHeaderField: "If-None-Match") == nil, "nothing kept: a plain GET")

    let body = Data(#"{"schema":1}"#.utf8)
    #expect(try kept.answer(url, status: 200, tag: #""abc""#, data: body, maxBytes: 1000) == body)
    #expect(kept.request(url).value(forHTTPHeaderField: "If-None-Match") == #""abc""#)
    #expect(try kept.answer(url, status: 304, tag: nil, data: Data(), maxBytes: 1000) == body)

    // another address is its own
    let other = URL(string: "http://127.0.0.1:4322/look.json")!
    #expect(kept.request(other).value(forHTTPHeaderField: "If-None-Match") == nil)
    #expect(throws: (any Error).self) { try kept.answer(other, status: 304, tag: nil, data: Data(), maxBytes: 1000) }

    // a 200 with no tag forgets the old copy; a larger answer than asked is refused
    #expect(try kept.answer(url, status: 200, tag: nil, data: body, maxBytes: 1000) == body)
    #expect(kept.request(url).value(forHTTPHeaderField: "If-None-Match") == nil)
    #expect(throws: (any Error).self) { try kept.answer(url, status: 200, tag: "x", data: body, maxBytes: 4) }
    #expect(throws: (any Error).self) { try kept.answer(url, status: 500, tag: nil, data: body, maxBytes: 1000) }
  }

  @Test func aKeptCopyLargerThanTheCallersLimitIsNotGiven() throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let kept = KeptFetch(folder: dir)
    let url = URL(string: "http://127.0.0.1:4322/badges.json")!
    _ = try kept.answer(url, status: 200, tag: "t", data: Data(count: 100), maxBytes: 1000)
    #expect(throws: (any Error).self) { try kept.answer(url, status: 304, tag: nil, data: Data(), maxBytes: 10) }
    #expect(kept.kept(url) == nil, "and is forgotten")
  }

  // MARK: The art folder

  @Test func artKeptInCachesMovesToApplicationSupport() throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let old = dir.appending(path: "Caches/emotes", directoryHint: .isDirectory)
    let new = dir.appending(path: "Support/emotes", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    try Data("png".utf8).write(to: old.appending(path: "stills_a.111111111111.png"))
    #expect(EmoteStore.keptArt(new, old: old) == new)
    #expect(FileManager.default.fileExists(atPath: new.appending(path: "stills_a.111111111111.png").path))
    #expect(!FileManager.default.fileExists(atPath: old.path))
    #expect(try new.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
  }

  // MARK: The ready set

  @Test func theReadySetIsEveryStillTheShellsAndTheFreeEightsAnimations() {
    let cat = EmoteFixture.catalog(tiered: true)
    let ready = GamePreload.readySet(cat, quick: cat.free, sounds: nil)
    let pictures = ready.filter { $0.kind == .picture }.map(\.url)
    for e in cat.list { #expect(pictures.contains(e.still)) }
    for u in cat.allShells { #expect(pictures.contains(u)) }
    #expect(cat.button.url.map(pictures.contains) == true)
    #expect(cat.chipIcon.map(pictures.contains) == true && cat.chipCounter.map(pictures.contains) == true)
    #expect(Set(pictures).count == pictures.count, "each file once")
    let anims = ready.filter { $0.kind == .animation }.map(\.url)
    #expect(anims == cat.free.compactMap { cat.emote($0)?.anim })
    #expect(!ready.contains { $0.kind == .sound }, "no sounds while SOUND is off")

    let rest = GamePreload.restSet(cat, quick: cat.free, sounds: nil)
    #expect(Set(rest.map(\.url)) == Set(EmoteFixture.paid.compactMap { cat.emote($0)?.anim }))
  }

  @Test func soundOnAddsTheFreeEightsSoundsAndTheRestTheirs() {
    let cat = EmoteFixture.catalog()
    let wav = Data("RIFF".utf8)
    let index = EmoteSoundIndex.read(
      Data(EmoteFixture.soundIndex(["crying-baton", "on-fire"], wav: wav).utf8), url: EmoteFixture.soundsURL)
    let ready = GamePreload.readySet(cat, quick: cat.free, sounds: index)
    #expect(ready.filter { $0.kind == .sound }.map(\.url) == [index?.sounds["crying-baton"]?.url].compactMap { $0 })
    let rest = GamePreload.restSet(cat, quick: cat.free, sounds: index)
    #expect(rest.contains { $0.url == index?.sounds["on-fire"]?.url && $0.size == wav.count })
  }

  /// An emote asked while the fill is fetching it is held in memory all the same, so its
  /// sound plays (Codex on #304).
  @Test func aFileAskedWhileTheFillFetchesItIsHeld() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let json = Data(EmoteFixture.json().utf8)
    let cat = EmoteFixture.catalog()
    let e = try #require(cat.emote("on-fire"))
    let gate = AsyncStream<Void>.makeStream()
    let store = EmoteStore(
      url: EmoteFixture.url, folder: dir.appending(path: "art"), kept: dir.appending(path: "kept.json"),
      fetch: { url, _ in
        if url == EmoteFixture.url { return json }
        guard url == e.anim else { throw PitchError("network") }
        for await _ in gate.stream { break }
        return Data("anim".utf8)
      })
    await store.load()
    let stash = Task { await store.stash(e.anim, sha: nil, bytes: nil) }
    try await Task.sleep(for: .milliseconds(20))
    let asked = Task { await store.animation(e) }
    try await Task.sleep(for: .milliseconds(20))
    gate.continuation.yield()
    #expect(await stash.value)
    #expect(await asked.value == Data("anim".utf8))
    #expect(store.held(e.anim) == Data("anim".utf8))
  }

  @Test func theFillRunsOnlyOnWiFiOrACable() {
    #expect(GamePreload.mayFill(satisfied: true, expensive: false, constrained: false, lowPower: false))
    #expect(!GamePreload.mayFill(satisfied: true, expensive: true, constrained: false, lowPower: false), "cellular")
    #expect(!GamePreload.mayFill(satisfied: true, expensive: false, constrained: true, lowPower: false), "Low Data Mode")
    #expect(!GamePreload.mayFill(satisfied: true, expensive: false, constrained: false, lowPower: true), "Low Power Mode")
    #expect(!GamePreload.mayFill(satisfied: false, expensive: false, constrained: false, lowPower: false))
  }

  // MARK: A launch

  @Test func theReadySetComesInFailuresCountAndTheRestFillsWhenAllowed() async throws {
    let dir = temp()
    defer { try? FileManager.default.removeItem(at: dir) }
    let site = EmotesTests.Site()
    site.set(EmoteFixture.url, Data(EmoteFixture.json().utf8))
    let cat = try #require(EmoteFixture.catalog() as EmoteCatalog?)
    // every still in but one, which fails; the free eight's animations; one paid one
    for e in cat.list { site.set(e.still, Data("still \(e.id)".utf8)) }
    site.set(try #require(cat.emote("ready")).still, nil)
    for id in cat.free { site.set(try #require(cat.emote(id)).anim, Data("anim \(id)".utf8)) }
    site.set(try #require(cat.emote("on-fire")).anim, Data("anim on-fire".utf8))
    let art = dir.appending(path: "art")
    let store = EmoteStore(url: EmoteFixture.url, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch)
    let preload = GamePreload(store: store, allowFill: { true })
    #expect(!preload.started && preload.fraction == 0)
    await preload.start(sound: false)
    #expect(preload.finished && preload.fraction == 1, "a failure counts as done")
    for id in cat.free {
      #expect(FileManager.default.fileExists(atPath: art.appending(path: "animations_\(id).\(String(repeating: String((cat.emote(id)?.n ?? 0) % 10), count: 12)).png").path))
    }
    #expect(store.held(try #require(cat.emote("crying-baton")).anim) == nil, "kept on the device, not in memory")
    await preload.filled()
    #expect(preload.filled == 1, "on-fire in; the others fail")

    // the next launch asks the site for nothing kept
    let asked = site.asked(try #require(cat.emote("crying-baton")).anim)
    let next = GamePreload(
      store: EmoteStore(url: EmoteFixture.url, folder: art, kept: dir.appending(path: "kept.json"), fetch: site.fetch),
      allowFill: { false })
    await next.start(sound: false)
    #expect(site.asked(try #require(cat.emote("crying-baton")).anim) == asked)
    await next.filled()
    #expect(next.filled == 0, "no fill off Wi-Fi")
  }
}
