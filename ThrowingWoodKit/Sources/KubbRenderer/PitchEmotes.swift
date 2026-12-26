import Foundation
import KubbPitch
import Observation

// Emotes on a pitch (3.0; the web's src/net/pitch.js "emotes", docs/EMOTES.md,
// docs/CLIENT.md "Emotes", PROTOCOL.md section 5 "emote"): the account's emotes for the
// picker, whether this device may send one now, what plays at the three places, and the
// card asked for again when the pitch says it does not own one. The screens draw it; the
// rules are the web's.
//
// Nearly anytime (Jamie, 2026-12-14: "I should be able to send emotes pretty much anytime
// in the game"): the button stays while this device aims; on a pitch a member sends them
// through the whole match and its end card; and a match on this device alone (solo against
// bots, a Backyard game, practice) has them too, played here only (`local`).

/// One emote playing at a place.
public struct EmoteShowing: Equatable, Sendable {
  /// The emote.
  public let id: String
  /// The name over it ("CROWD · NAME" for a watcher's), none for this device's own.
  public let tag: String?
  /// A newer emote at the place replaces this one: its number tells them apart.
  public let serial: Int
  /// When it goes (ms): the emote's time from when it showed, again from when its
  /// animation started (`animated`).
  public internal(set) var until: Int
  /// How long it plays.
  public let ms: Int
  /// At the crowd's place, the side of the screen it comes in from (`CrowdSide.of` its
  /// sender); the right elsewhere and on a match on this device alone.
  public var side: CrowdSide = .right
}

@MainActor @Observable public final class PitchEmotes {
  /// Emotes are shown on this device (the switch, or the account's preview), on a pitch
  /// that speaks revision 3 (`turn`).
  public private(set) var on = false
  /// The account's emotes (`GET account/emotes`): what it owns, its favorites and counts;
  /// nil until it answers (the picker then offers the free eight).
  public private(set) var mine: MyEmotes?
  /// What plays at each place now.
  public private(set) var places: [EmotePlace: EmoteShowing] = [:]
  /// The button rests until then (ms) after a send.
  public private(set) var restUntil = 0

  /// Reads the account's emotes (the app gives `EmotesCalls.mine`); nil reads nothing.
  @ObservationIgnored public var loadMine: (@MainActor () async throws -> MyEmotes?)?
  /// The catalog and its art.
  @ObservationIgnored public var store: EmoteStore = .shared
  @ObservationIgnored weak var owner: OnlinePitch?
  @ObservationIgnored var cards: PitchCards?
  @ObservationIgnored private var asked = 0
  @ObservationIgnored private var cardAt: Int?
  @ObservationIgnored private var serial = 0

  /// The app's SOUND, with the app active and the pitch on the screen: off, every emote
  /// is silent and no sound is fetched (no new setting: Jamie, 2026-12-14).
  @ObservationIgnored public var soundOn: @MainActor () -> Bool = { false }
  /// Where the sounds go (the app's `PitchAudio.emote`); nil, silent.
  @ObservationIgnored public var soundOut: (@MainActor (EmoteSoundCue) -> Void)?
  /// How loud and over what (`EmoteSoundMix`).
  @ObservationIgnored private var mix = EmoteSoundMix()
  /// The serial whose sound each place started: an emote sounds once.
  @ObservationIgnored private var sounded: [EmotePlace: Int] = [:]
  /// The review pictures make no sound.
  @ObservationIgnored private var quiet = false

  /// A match on this device alone, with no pitch server (solo against bots, a Backyard
  /// game, practice): where this device's own emotes play, the near place while it plays
  /// and the crowd's while it only watches. Nil on a pitch and away from a match (what
  /// plays then goes). They play here with their sound, are never sent or counted in Most
  /// used; a bot may answer (`onPersonEmote`, `bot`).
  public var local: EmotePlace? {
    didSet {
      if local == nil, oldValue != nil { clear() }
      // a match starting takes the favorites another device chose
      if local != nil, oldValue == nil { again() }
    }
  }
  /// A signed-in account (the app's): a guest has no button. Asked only with no pitch;
  /// on a pitch the card says it.
  @ObservationIgnored public var signedIn: @MainActor () -> Bool = { false }
  /// Expires what plays where no pitch's frames do (`local`).
  @ObservationIgnored private var sweep: Task<Void, Never>?
  /// The time it reads and waits on: the system's, or a test's (`KitClock`).
  @ObservationIgnored private let clock: any KitClock

  public init(clock: any KitClock = SystemClock()) { self.clock = clock }

  /// Emotes shown or not (the switch or the preview changed): the pitch joined again, so
  /// it sends this connection emotes or stops; off, nothing plays; on, the catalog and the
  /// account's are read.
  public func turn(_ now: Bool) {
    guard now != on else { return }
    on = now
    if now {
      Task { [store] in await store.load() }
      loadMineNow()
    } else {
      places = [:]
      stopSounds()
    }
    if let pitch = owner?.pitch, pitch.status == .open { pitch.rejoin() }
  }

  /// This device may send one now (the web's `mayEmote`): emotes shown, and on a pitch
  /// one of its stages that takes them (`sends`), a signed-in card held, joined at revision
  /// 3; with no pitch, a match on this device (`local`) and a signed-in account. Whether
  /// this device aims does not matter: the button stays through the throw. A card the
  /// pitch did not take is refused `no-card`, which asks for a new one (`refused`).
  public var may: Bool {
    guard on else { return false }
    guard let owner else { return local != nil && signedIn() }
    guard Self.sends(owner.stage), cards?.current() != nil else { return false }
    let pitch = owner.pitch
    return pitch.speaksCards && pitch.isJoined && pitch.joinedRevision >= PitchClient.revisionCards
  }
  /// The Emotes button: whenever it may send, the player's own aim and throw included.
  public var buttonShown: Bool { may }

  /// A pitch's stages where emotes are sent and shown: the match, its end card with it
  /// (the match stays until the next starts or the host goes back to the lobby).
  public static func sends(_ stage: OnlinePitch.Stage) -> Bool { stage == .match }
  public func resting(_ now: Int? = nil) -> Bool { (now ?? clock.ms) < restUntil }

  /// The picker's first page: the favorites (the free eight until any are chosen or the
  /// account answers), 4 by 2.
  public var picker: [String] { EmoteRules.quickEight(store.catalog, mine) }
  /// The picker's pages: the favorites, then every other emote owned, eight a page.
  public var pickerPages: [[String]] { EmoteRules.pickerPages(store.catalog, mine) }

  /// One emote out, at most one each 2 s; this device's own plays here at once (the pitch
  /// sends it no echo). False when nothing went.
  @discardableResult public func send(_ id: String, now: Int? = nil) -> Bool {
    let now = now ?? clock.ms
    if owner == nil {
      // this device's match alone: shown here, never sent
      guard may, !resting(now), let place = local, store.catalog?.knows(id) != false else { return false }
      restUntil = now + EmoteTune.cooldownMs
      show(place, id, tag: nil, now: now)
      sweepLater()
      if place != .crowd { onPersonEmote?(id, nil) }
      return true
    }
    guard may, !resting(now), let owner, owner.pitch.sendEmote(id) else { return false }
    restUntil = now + EmoteTune.cooldownMs
    play(from: owner.pitch.you, id, now: now)
    if !owner.observing { onPersonEmote?(id, owner.controller.playingSide) }
    return true
  }

  /// Someone else's (`{ t: "emote", m, id }`): in a match, at their place. An id the
  /// catalog does not know may have been published since joining. The store
  /// checks at most once per five minutes, including on a guest display.
  func heard(from: String, id: String, now: Int? = nil) {
    let now = now ?? clock.ms
    guard on, let stage = owner?.stage, Self.sends(stage) else { return }
    if let owner, !owner.isWatcher(from) { onPersonEmote?(id, owner.controller.playingSide(of: from)) }
    if store.catalog?.knows(id) == true {
      play(from: from, id, now: now)
    } else {
      let match = owner?.controller.head?.n
      Task { [weak self] in
        guard let self, let cat = await store.load(), cat.knows(id), on, let stage = owner?.stage, Self.sends(stage),
          owner?.controller.head?.n == match
        else { return }
        play(from: from, id, now: clock.ms)
      }
    }
  }

  /// The pitch refused an emote (`error`, `re: "emote"`): nothing is said; one the card
  /// does not own (bought since it was made) or no card asks for a new card.
  func refused(_ code: String?) {
    if code == "not-owned" || code == "no-card" { cardAgain(bought: false) }
  }

  /// Bought in the shop: a new card (it carries what is owned), joined again.
  /// With no pitch (`local`) there is no card: the account's emotes are asked again.
  public func bought() {
    if cards == nil { loadMineNow() } else { cardAgain(bought: true) }
  }
  /// Favorites saved in the shop: the picker takes them (no new card: they are not on it).
  /// A read still out began before this save, so its answer would undo it: it no longer
  /// counts (Codex on #281).
  public func favSaved(_ mine: MyEmotes) {
    guard on else { return }
    asked += 1
    self.mine = mine
  }
  /// Signed in, out or as another: the account's emotes dropped and asked again (only
  /// the newest answer counts).
  public func accountChanged() {
    mine = nil
    loadMineNow()
  }

  /// The favorites may have changed on another device (a match starting here, the app back
  /// in front): asked again once there is an answer to replace, which stays until then.
  public func again() {
    if mine != nil { loadMineNow() }
  }

  /// The review pictures only (a simulator's, over a solo match with no pitch): shown,
  /// with this account's emotes, and these playing until they are replaced.
  public func review(mine: MyEmotes?, playing: [(EmotePlace, String, String?)], crowdSide: CrowdSide = .right) {
    on = true
    quiet = true
    self.mine = mine
    for (place, id, tag) in playing {
      serial += 1
      places[place] = EmoteShowing(id: id, tag: tag, serial: serial, until: .max, ms: 600_000, side: crowdSide)
    }
  }

  /// Each frame: an emote whose time is up goes; on a pitch nothing plays outside the
  /// stages that show them.
  public func frame(now: Int) {
    guard !places.isEmpty else { return }
    if let owner, !Self.sends(owner.stage) {
      clear()
    } else if places.values.contains(where: { $0.until <= now }) {
      places = places.filter { $0.value.until > now }
    }
  }

  /// Nothing plays: every place empty, every emote sound faded.
  public func clear() {
    sweep?.cancel()
    sweep = nil
    guard !places.isEmpty else { return }
    places = [:]
    stopSounds()
  }

  /// With no pitch to give frames, what plays goes when its time is up (again from when
  /// its animation starts): woken at the soonest end until nothing plays.
  private func sweepLater() {
    guard owner == nil, !quiet, sweep == nil else { return }
    sweep = Task { [weak self, clock] in
      while true {
        guard let self, !Task.isCancelled else { return }
        guard let next = places.values.map(\.until).min() else {
          sweep = nil
          return
        }
        let wait = max(16, min(next - clock.ms, 60_000))
        try? await clock.sleep(for: .milliseconds(wait))
        guard !Task.isCancelled else { return }
        frame(now: clock.ms)
      }
    }
  }

  /// The emote at a place began to animate: it plays its whole time from now, and its
  /// sound from frame zero.
  public func animated(_ place: EmotePlace, serial: Int, now: Int? = nil) {
    let now = now ?? clock.ms
    guard var p = places[place], p.serial == serial else { return }
    p.until = now + p.ms
    places[place] = p
    startSound(place, p, now: now)
  }

  /// Under Reduce Motion the still is the emote's whole picture: its sound starts as it
  /// shows.
  public func stillShown(_ place: EmotePlace, serial: Int, now: Int? = nil) {
    let now = now ?? clock.ms
    guard let p = places[place], p.serial == serial else { return }
    startSound(place, p, now: now)
  }

  // MARK: The bots' emotes (engine 3.2.1 `banter`, BotBanter; docs/EMOTES.md "Bots")

  /// A person's emote went (this device's, or a player's heard on a pitch): the app asks
  /// the engine whether a bot answers (`BotBanter.answer`), with the sender's side.
  @ObservationIgnored public var onPersonEmote: (@MainActor (_ id: String, _ side: String?) -> Void)?
  /// A throw plays or is in flight: a bot's emote waiting its delay is dropped.
  @ObservationIgnored public var botQuiet: @MainActor () -> Bool = { false }
  @ObservationIgnored private var botTask: Task<Void, Never>?
  @ObservationIgnored private var botSerial = 0

  /// A bot's emote, after its delay: at its side's place on a pitch; in a match on this
  /// device alone across the pitch (far), or at the near place for a bot on the person's
  /// side. A newer one replaces one still waiting. Shown whenever emotes are on, signed in
  /// or not; never sent, counted or kept.
  public func bot(_ e: BotEmote) {
    guard on else { return }
    botSerial += 1
    let n = botSerial
    botTask?.cancel()
    botTask = Task { [weak self, clock] in
      try? await clock.sleep(for: .milliseconds(max(0, e.delay)))
      guard let self, !Task.isCancelled, n == botSerial, on, !botQuiet() else { return }
      guard store.catalog?.knows(e.id) != false else { return }
      let place: EmotePlace
      if owner != nil {
        guard let stage = owner?.stage, Self.sends(stage) else { return }
        place = EmotePlace.of(e.side, near: nearSide)
      } else {
        guard let mine = local, mine != .crowd else { return }
        place = e.withPerson == true ? .near : .far
      }
      show(place, e.id, tag: EmoteWords.tag(e.shownName, place: place), now: clock.ms)
      sweepLater()
    }
  }

  // MARK: Sound (Jamie, 2026-12-14; docs/FEEL.md "Emotes")

  /// An emote's sound as its picture starts: once, while SOUND is on, only when it is in
  /// memory already and checks out (`EmoteStore.heldSamples`: the catalog's revision, the
  /// animation's, the SHA-256); else silent, never waited for.
  private func startSound(_ place: EmotePlace, _ p: EmoteShowing, now: Int) {
    guard !quiet, sounded[place] != p.serial else { return }
    sounded[place] = p.serial
    guard soundOn(), let out = soundOut, let e = store.catalog?.emote(p.id), let samples = store.heldSamples(e)
    else { return }
    let ms = samples.count * 1000 / EmoteSoundIndex.sampleRate
    guard case .play(_, let gain) = mix.start(place, ms: ms, now: now) else { return }
    out(.start(samples, place, gain: gain))
  }

  /// Every emote sound fades out (emotes off, the match over).
  private func stopSounds() {
    mix.stopAll()
    sounded = [:]
    soundOut?(.stopAll)
  }

  // MARK: -

  func play(from: String, _ id: String, now: Int) {
    guard let owner else { return }
    let place = place(of: from)
    let tag = from == owner.pitch.you ? nil : EmoteWords.tag(owner.controller.nameOf(from), place: place)
    show(place, id, tag: tag, side: CrowdSide.of(from), now: now)
  }

  /// An emote sent during a match that plays again, while the catalog knows it.
  func replayed(_ e: KeptEmote, near: String) {
    guard store.catalog?.knows(e.id) == true else { return }
    show(EmotePlace.of(e.by, near: near), e.id, tag: nil, now: clock.ms)
    sweepLater()
  }

  /// An emote takes a place: a player's place's sound fades (12 ms) as the newer one
  /// replaces it; its own sound is fetched with its animation (the view's), the first time.
  func show(_ place: EmotePlace, _ id: String, tag: String?, side: CrowdSide = .right, now: Int) {
    let ms = store.catalog?.emote(id)?.ms ?? store.catalog?.playMs ?? EmoteTune.playMs
    serial += 1
    places[place] = EmoteShowing(id: id, tag: tag, serial: serial, until: now + ms, ms: ms, side: side)
    if mix.replaced(place, now: now) { soundOut?(.fade(place)) }
    if soundOn(), let e = store.catalog?.emote(id) {
      Task { [store] in _ = await store.sound(e) }
    }
  }

  /// A watcher's in the crowd's bubble; a player's on the near side when theirs is at the
  /// bottom of this view, else the far (the web's `emotePlace`).
  func place(of member: String) -> EmotePlace {
    guard let owner else { return .crowd }
    if owner.isWatcher(member) { return .crowd }
    let side = member == owner.pitch.you ? owner.controller.playingSide : owner.controller.playingSide(of: member)
    return EmotePlace.of(side, near: nearSide)
  }

  /// The side at the bottom of this view: this device's, or for a watcher the wide view's
  /// Team A, or the thrower's side in the thrower's view (the web's `nearSide`).
  var nearSide: String {
    guard let owner else { return "A" }
    if !owner.observing, let mine = owner.controller.playingSide { return mine }
    if owner.board.wideOn { return "A" }
    let s = owner.board.need?.side
    return s == "A" || s == "B" ? s! : "A"
  }

  /// A card that knows what this player owns: after a purchase, or when the pitch said it
  /// does not own one or there is no card; for a refusal at most once in 10 s.
  private func cardAgain(bought: Bool, now: Int? = nil) {
    let now = now ?? clock.ms
    guard let cards else { return }
    if !bought, let at = cardAt, now - at < EmoteTune.cardGapMs, now >= at { return }
    cardAt = now
    Task { [weak self] in
      let token = await cards.renew()
      guard let self else { return }
      if let token, token.hasPrefix("tw1.") { owner?.pitch.rejoin() }
      loadMineNow()
    }
  }

  /// The account's emotes; the quick eight's animations, stills and bubbles fetched ahead.
  private func loadMineNow() {
    asked += 1
    let n = asked
    guard on, let loadMine else { return }
    Task { [weak self] in
      let mine: MyEmotes?
      do { mine = try await loadMine() } catch { return }  // the free eight until it answers
      guard let self, n == asked else { return }
      self.mine = mine
      if let mine {
        await store.load()
        store.prefetch(EmoteRules.quickEight(store.catalog, mine), sounds: soundOn())
      }
    }
  }
}
