import KubbEngine
import KubbPitch
import KubbRenderer
import Observation
import SwiftUI

// The badge levels at the end of a game (the MatchEnd board, the 3.0 polish: "one card in
// place of three"; the web's src/game/badge-flow.js `badgesOnCard`): the end card shows at
// once, and the badge levels this game earned you fill its row when the facts are in; no
// moment over it. A guest sees one wood strip instead, "Sign in and games like this earn
// badges.", whose SIGN IN opens the sign-in sheet and keeps the game (a pitch's by claiming
// its seat, a solo game by sending it with the session).
//
// Only while versions.json's `social` names `accounts` and `badges`, for a game on an
// engine with badges (2.1 and later), never a Kid match, a sealed pitch or a watcher.

/// The end card's badge row, or a guest's strip, for one game.
@MainActor @Observable final class EndBadges {
  /// Which game it is of: a pitch's code and match number, or a solo match's final hash.
  let key: String
  /// The badge levels the game made new for you (empty: no row).
  var changes: [BadgeChange]
  /// What you have with this game counted (a badge's sheet opened from the row).
  var after: [String: BadgeCount]
  /// A guest: the strip in place of the row.
  var guest: Bool
  /// What keeping the game said ("Kept. These are yours."), in the strip's place.
  var said: String?
  var keeping = false
  init(key: String, changes: [BadgeChange] = [], after: [String: BadgeCount] = [:], guest: Bool) {
    self.key = key
    self.changes = changes
    self.after = after
    self.guest = guest
  }
}

/// The chips a match on this device paid you, and your balance after (the web's
/// end-chips.jsx, the MEnd board), for the end card of the match `key`.
struct EndChips: Equatable {
  let key: String
  let amount: Int
  let balance: Int
}

extension GameModel {
  /// Badges are shown: both switches on (the web's `socialOn("badges")` and
  /// `socialOn("accounts")`).
  var badgesShown: Bool { socialOn(.accounts) && socialOn(.badges) }

  /// The alerts ask (the MatchEnd board's third panel): after a signed-in player's first
  /// online match that is not on a house pitch, once a device, in place of the winner
  /// card's buttons when they leave it (NEXT GAME, LOBBY or HOME). iOS's own question comes
  /// only after FOLLOW, never at launch. The web has none until web push.
  var alertsAskDue: Bool {
    guard let online, account.account != nil, !online.observing, !online.kidPitch, online.houseLevel == nil,
      pitch?.need?.kind == "over"
    else { return false }
    return !UserDefaults.standard.bool(forKey: Self.alertsAskedKey)
  }

  static let alertsAskedKey = "pitch.alertsAsked"

  /// The ask was shown: never again on this device, whatever the answer.
  func alertsAsked() { UserDefaults.standard.set(true, forKey: Self.alertsAskedKey) }

  /// FOLLOW: follows the pitch (as the lobby's FOLLOW does), then asks iOS for alerts.
  /// Nil once followed; a refusal's words (`WatchWords.refusal`) when the follow failed,
  /// and then iOS is not asked.
  func followAfterMatch() async -> String? {
    guard let code = online?.link.code else { return WatchWords.offline }
    do {
      try await WatchCalls(send: account.api.sendCall).watch(code)
    } catch {
      return WatchWords.refusal((error as? PitchError)?.code ?? "closed")
    }
    await PushAlerts.shared.ask()
    return nil
  }

  /// The match is over (the winner is known): the end card shows at once, and its badge
  /// row is worked out, once a match (the web's `badgesOnCard`). A signed-out player sees
  /// the guest strip at once. A signed-in player's solo match is sent with the session
  /// first (`POST game`), so it earns Throws and Matches.
  func matchEnded() {
    guard bots == nil else { return }  // the bots' own match pays nobody
    countMatchFinished()
    if let w = pitch?.need?.winner?.winner { endOnlineGame(winner: w) }
    keepGuestGame()
    startBadgeMoment()
  }

  /// A guest's solo game of today, kept on this device for Your games and to go with
  /// them when they sign in (`GuestBackyardGames`, the web's `keepSoloGuest`): the result
  /// from the player's side (Team A's first seat), the bots by name. Only while accounts
  /// are on and nobody is signed in.
  private func keepGuestGame() {
    guard online == nil, sealed == nil, screen == .match, account.isOn, account.player == nil,
      pitch?.need?.kind == "over", let found = save.finishedMatch(), found.complete, let key = found.finalHash
    else { return }
    let won: Bool? = found.winner == "A" ? true : found.winner == "B" ? false : nil
    let names = lineup.names
    GuestBackyardGames().keep(
      GuestBackyardGame(
        at: Int(Date().timeIntervalSince1970 * 1000), won: won, vs: names.b, with: names.a,
        scene: pitch?.scene.look, key: key, message: Self.soloGame(found).ascii))
  }

  /// Reserve both kinds before waiting on the network. A later sign-in by the
  /// same player retries unfinished games, once per sign-in and only today.
  @discardableResult
  func sendGuestGames() async -> Int {
    guard account.isOn, let who = account.account?.id else { return 0 }
    if let sending = guestSending[who] { return await sending.value }
    let store = GuestBackyardGames()
    let list = store.reserve(for: who)
    let pitches = GuestGames.today()
    let fresh = Set(store.reservePitchClaims(pitches.map { "\($0.code)#\($0.n)" }, for: who))
    let claims = pitches.filter { fresh.contains("\($0.code)#\($0.n)") }
    guard !list.isEmpty || !claims.isEmpty else { return 0 }
    let api = account.api
    let sending = Task { @MainActor [weak self] in
      var kept = 0
      for g in list {
        guard let message = g.message else { continue }
        guard self?.account.account?.id == who else { return kept }
        let body = JS.object([("g", JS.raw(JSONText(message))), ("forAccount", .string(who))])
        if (try? await api.send("game", method: "POST", body: body)) != nil {
          store.finished(g)
          kept += 1
        }
      }
      for g in claims {
        guard let self, self.account.account?.id == who else { return kept }
        do {
          guard try await self.claimSeat(code: g.code, n: g.n, forAccount: who) != nil else { continue }
          kept += 1
        } catch let error as PitchError where ["claimed", "expired", "not-yours", "bad-proof"].contains(error.code) {
          // A refused seat is finished too, but never count it as a new save.
        } catch {
          continue
        }
        store.finishedPitch("\(g.code)#\(g.n)", for: who)
      }
      return kept
    }
    guestSending[who] = sending
    let kept = await sending.value
    guestSending[who] = nil
    guard account.account?.id == who else { return 0 }
    if kept > 0 { await account.cards.renew() }
    return kept
  }

  /// The match moved on (a new match, the lobby): its row goes with it.
  func dropMoment() {
    endBadges = nil
    endChips = nil
    playedLive = online
    // Read at match start. Once the server verifies, a fresh list could
    // already include this game and the local preview would count it twice.
    guard badgesShown, let online, !online.observing, !online.kidPitch,
      let n = online.controller.head?.n, let owner = account.player?.id,
      Badges.engineHas(online.controller.engine.engineVersion)
    else { badgeStart = nil; return }
    let key = "\(online.link.code)#\(n)"
    guard badgeStart?.key != key || badgeStart?.owner != owner else { return }
    let calls = BadgeCalls(send: account.api.sendCall)
    badgeStart = (key, owner, Task { await calls.momentSelf(signedIn: true) })
  }

  /// Starts working the row out.
  private func startBadgeMoment() {
    guard badgesShown, sealed == nil, pitch?.need?.kid != true, pitch?.need?.kind == "over" else { return }
    let key: String?
    if let online {
      key = startPitchMoment(online)
    } else {
      key = startSoloMoment()
    }
    // a guest: the strip at once (the web's `strip()` when the account is known)
    if let key, account.player == nil, endBadges?.key != key { endBadges = EndBadges(key: key, guest: true) }
  }

  // REPLAY has its own board. A late receipt or badge belongs to the finished
  // game underneath it, until the player leaves or starts another match.
  private func keepsSoloCard(_ key: String) -> Bool {
    screen.keepsEndCard && momentFor == key && online == nil && sealed == nil
      && offline?.need?.kind == "over" && save.finishedMatch()?.finalHash == key
  }

  private func startSoloMoment() -> String? {
    guard let found = save.finishedMatch(), found.complete, Badges.engineHas(found.engine),
      let key = found.finalHash, momentFor != key
    else { return nil }
    momentFor = key
    let inputs = MomentInputs(
      start: found.start, log: zip(found.actions, found.hashes).map { ($0, Optional($1)) })
    let store = account
    // the name the match was played under: the profile's for a signed-in player
    let deviceName = playedName
    let names = pitch?.names
    let owner = store.player?.id
    let queue = recordings
    let game = owner.map { queue.begin(owner: $0, message: Self.soloGame(found).ascii) }
    Task { @MainActor [weak self] in
      let who = await BadgeCalls(send: store.api.sendCall).momentSelf(signedIn: owner != nil)
      if let game {
        guard let answer = await queue.send(game, current: store.player?.id, using: store.api.sendCall),
          store.player?.id == owner else { return }
        if let self, let tag = answer["tag"]?.string, self.keepsSoloCard(key) { self.keptGame = (key, tag) }
        // the chips row first: the answer is all it needs (paid at once from `final`), and
        // the card's renewal is another call that may wait behind the api's check
        if let self, self.chipsAsked, let paid = MatchReceipt.read(answer),
          (self.socialOn(.chips) || paid.preview), store.player?.id == owner,
          self.keepsSoloCard(key)
        {
          self.endChips = EndChips(key: key, amount: paid.amount, balance: paid.balance)
        }
        await store.cards.renew()
      }
      guard let who, store.player?.id == owner, who.guest == (owner == nil) else { return }
      let shown = names.map { $0.valid(.player, deviceName).ok } == true ? deviceName : (found.name ?? deviceName)
      let seat = MomentSeat(
        name: shown, king: store.account?.card?.king, me: true,
        guest: who.guest, known: who.mine?.known ?? [:])
      let cards = await Self.work(
        engine: found.engine, app: GameModel.version, inputs: inputs, where: "device", players: [seat])
      // still this match's winner card: not a rematch started meanwhile
      guard let self, store.player?.id == owner, self.keepsSoloCard(key) else { return }
      self.show(cards, key: key)
    }
    return key
  }

  private func startPitchMoment(_ online: OnlinePitch) -> String? {
    let controller = online.controller
    guard !online.observing, !online.kidPitch, let n = controller.head?.n,
      Badges.engineHas(controller.engine.engineVersion)
    else { return nil }
    let key = "\(online.link.code)#\(n)"
    guard momentFor != key else { return nil }
    momentFor = key
    // opened again after it ended (Your games, the pitch's link): it was paid and its badges
    // counted then, so a signed-in player's card says neither again, as on the web
    guard playedLive === online || account.player == nil else { return nil }
    let code = online.link.code
    let engine = controller.engine.engineVersion
    let store = account
    let owner = store.player?.id
    let before = badgeStart?.key == key ? badgeStart : nil
    if let owner, chipsAsked { startPitchChips(code: code, n: n, key: key, owner: owner) }
    Task { @MainActor [weak self] in
      // the winner card can show before the pitch confirms the last action (a slow
      // connection): wait for it, up to 20 seconds, while this match is still on the screen
      var ready = controller.finishedInputs
      for _ in 0..<20 where ready == nil {
        try? await Task.sleep(for: .seconds(1))
        guard let self, self.online?.controller === controller, controller.head?.n == n else { return }
        ready = controller.finishedInputs
      }
      guard var inputs = ready else { return }
      // a best-of series with this match in it (a 2.0 host's best of; the facts keep it, no badge reads it since engine 2.1.2)
      let doc = try? JSONNode.parse(controller.pitch.document)
      inputs.series = Badges.momentSeries(doc?["series"], n: n, win: self?.pitch?.need?.winner?.winner)
      let you = controller.pitch.you
      let members = controller.pitch.members
      let players = controller.match?["players"]
      let baseline: (guest: Bool, mine: MyBadges?)?
      if let before {
        guard before.owner == owner else { return }
        baseline = await before.task.value
      } else {
        baseline = await BadgeCalls(send: store.api.sendCall).momentSelf(signedIn: owner != nil)
      }
      guard let who = baseline, store.player?.id == owner else { return }
      let mine = who.mine
      var seats: [MomentSeat] = []
      for side in ["A", "B"] {
        for (i, p) in (players?[side]?.items ?? []).enumerated() {
          guard p["cpu"]?.bool != true, let id = p["id"]?.string else { continue }
          let me = id == you
          let card = members.first { $0["id"]?.string == id }?["card"]
          let hasCard = card?.kind == .object
          seats.append(
            MomentSeat(
              side: side, seat: i + 1, name: card?["name"]?.string ?? p["name"]?.string ?? "",
              king: card?["king"]?.string ?? (me ? store.account?.card?.king : nil),
              me: me,
              guest: me ? who.guest : !hasCard,
              known: me && mine != nil ? mine!.known : Badges.known(card?["badges"])))
        }
      }
      // signed in, but the pitch has no card of ours (a revision 2 join): the match is kept
      // for the account by the seat's proof, quietly (API.md "Claiming a match")
      let ownCard = members.first { $0["id"]?.string == you }?["card"]?.kind == .object
      if mine != nil, !ownCard, seats.contains(where: \.me) {
        Task { _ = try? await self?.claimSeat(code: code, n: n, forAccount: owner) }
      }
      let cards = await Self.work(
        engine: engine, app: GameModel.version, inputs: inputs, where: "pitch", players: seats)
      // still this match's end card, MENU, Settings or a share over it included (the web's
      // `mode === "match"`; the solo row's `keepsEndCard`)
      guard let self, store.player?.id == owner, self.momentFor == key, self.pitchCardIs(code: code, n: n)
      else { return }
      self.show(cards, key: key)
    }
    return key
  }

  /// The end card on the screen is match `n` of pitch `code`'s.
  private func pitchCardIs(code: String, n: Int) -> Bool {
    screen.keepsEndCard && online?.link.code == code && online?.controller.head?.n == n
  }

  /// Still match `n` of pitch `code`'s end card, for the account that played it.
  private func pitchChipsFor(_ key: String, code: String, n: Int, owner: String) -> Bool {
    account.player?.id == owner && momentFor == key && pitchCardIs(code: code, n: n)
  }

  /// The chips match `n` of pitch `code` paid, on its end card once the api has verified it
  /// (the web's pitch.js `pitchChips`, web 3.2.23; before, a pitch's end card never showed
  /// them): `account/chips` asked a few times for the payment naming this match
  /// (`PitchChips`). Signed in only; shown as a solo match's are, while `social.chips` is
  /// on or for a preview account.
  private func startPitchChips(code: String, n: Int, key: String, owner: String) {
    let calls = ChipsCalls(send: account.api.sendCall)
    guard let room = online else { return }
    let made = room.pitch.paymentMade
    Task { @MainActor [weak self, weak room] in
      let current: @MainActor () -> Bool = { [weak self, weak room] in
        guard let self, let room, self.online === room, room.pitch.paymentMade == made else { return false }
        return self.pitchChipsFor(key, code: code, n: n, owner: owner)
      }
      let paid = await PitchChips.receipt(
        calls: calls, owner: owner, pitch: code, made: made, n: n, still: current)
      guard let self, let paid, current(), paid.preview || self.socialOn(.chips) else { return }
      self.endChips = EndChips(key: key, amount: paid.amount, balance: paid.balance)
    }
  }

  /// Your own card of the facts on the end card: its row, or a guest's strip.
  private func show(_ cards: [MomentCard], key: String) {
    guard let mine = cards.first(where: \.me) else { return }
    if mine.guest {
      if endBadges?.key != key { endBadges = EndBadges(key: key, guest: true) }
    } else if mine.hasNews {
      endBadges = EndBadges(key: key, changes: mine.changes, after: mine.after, guest: false)
    }
  }

  /// The facts on a fresh engine of the match's own release, off the main thread (the
  /// whole match is played again). Empty when it cannot be worked out.
  nonisolated private static func work(
    engine version: String, app: String, inputs: MomentInputs, where place: String, players: [MomentSeat]
  ) async -> [MomentCard] {
    let date = Badges.today()
    return await Task.detached(priority: .userInitiated) {
      do {
        let engine = try Engine(minor: Engine.majorMinor(version), appVersion: app)
        return try Badges.moment(engine: engine, inputs: inputs, where: place, date: date, players: players)
      } catch {
        // the end card goes on without the facts; the error is the app's to know of
        await MainActor.run { _ = ErrorReporter.shared.report(error, engine: version, mode: .other) }
        return []
      }
    }.value
  }

  func retryRecordings() async {
    guard account.isOn, account.account != nil else { return }
    if await recordings.retry(current: { account.account?.id }, using: account.api.sendCall) > 0 {
      await account.cards.renew()
    }
  }

  /// The match's `g` as the api reads it (FinishedSoloMatch.game: the web's record.js
  /// `matchRecord`, with the last snapshot when it fits).
  static func soloGame(_ found: FinishedSoloMatch) -> JS {
    found.game(client: "ios")
  }

  /// This seat of match `n` on the pitch kept for the signed-in account, by the proof of
  /// the member key this device holds for the pitch (never sent).
  func claimSeat(code: String, n: Int, forAccount: String? = nil) async throws -> ClaimAnswer? {
    guard let key = KeychainPitchIdentities.shared.load(pitch: code, observing: false)?.key else { return nil }
    return try await BadgeCalls(send: account.api.sendCall).claim(pitch: code, n: n, key: key, forAccount: forAccount)
  }

  /// "Sign in to keep these": the sign-in sheet, then the match kept. The words to say
  /// after, or nil when nothing came of it.
  func keepMomentMatch() async -> String? {
    guard await signIn() else { return nil }
    if let online {
      guard let n = online.controller.head?.n,
        let answer = try? await claimSeat(code: online.link.code, n: n)
      else { return nil }
      await account.cards.renew()  // the next join carries the new counts
      return answer.pending ? MomentWords.keptLater : MomentWords.kept
    }
    guard let found = save.finishedMatch() else { return nil }
    // kept only once the api took it; else the card keeps its SIGN IN to try again
    guard let owner = account.account?.id else { return nil }
    let game = recordings.begin(owner: owner, message: Self.soloGame(found).ascii)
    guard await recordings.send(game, current: owner, using: account.api.sendCall) != nil,
      account.account?.id == owner else { return nil }
    await account.cards.renew()
    return MomentWords.keptLater
  }

}

extension AccountAPI {
  /// The account's door as Watch and Badges take it.
  var sendCall: WatchCalls.Send {
    { [self] path, method, body in try await self.send(path, method: method, body: body) }
  }
}
