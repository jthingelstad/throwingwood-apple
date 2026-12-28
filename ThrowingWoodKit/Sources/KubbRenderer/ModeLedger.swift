import Foundation
import KubbPitch

/// The mode list has different rows from the Kubb list. A pending result
/// never pays until the server has played the game and given a verdict.
struct ModeEntry: Identifiable {
  let id: String
  let variant: String
  let at: Date
  let pitch: String?
  let code: String?
  let people: [String]
  let n: Int?
  let game: String?
  let over: Bool
  let won: Bool?
  let checked: Bool?
  let chips: Int?
  let yours: Bool
  /// The badge levels it brought, nil until they are counted, a moment after the chips.
  let badges: [Brought]?
  struct Brought: Equatable { let id, level: String }
  let old: Bool
  let time: Int?
  /// A race too close to call: over, and nobody won it.
  let tooClose: Bool

  init?(_ record: JSONNode, variant: String) {
    guard record["variant"]?.string == variant, let stamp = record["at"]?.double, stamp > 0,
      let over = record["over"]?.bool else { return nil }
    self.variant = variant
    self.over = over
    at = Date(timeIntervalSince1970: stamp / 1000)
    pitch = record["pitch"]?["name"]?.string
    code = record["pitch"]?["code"]?.string.flatMap { PitchLink($0)?.code == $0 ? $0 : nil }
    n = record["n"]?.int
    game = record["game"]?.string
    id = record["id"]?.string ?? (record["pitch"]?["tag"]?.string ?? code ?? String(stamp)) + "-" + String(n ?? 0)
    people = (record["vs"]?.items ?? []).prefix(8).map { row in
      if let bot = row["bot"]?.string, Backyard.levels.contains(bot) { return LobbyWords.levelWord(bot) }
      return row["name"]?.string ?? row["tag"]?.string ?? gameText("Guest")
    }
    won = record["won"]?.bool
    checked = record["checked"]?.bool
    old = record["old"]?.bool == true
    chips = record["chips"]?.int
    yours = record["turn"]?.string != nil && record["turn"]?.string == record["side"]?.string
    badges = record["badges"].flatMap { list in
      list.kind != .array ? nil : list.items.compactMap { row in
        guard let id = row["id"]?.string, let level = row["level"]?.string else { return nil }
        return Brought(id: id, level: level)
      }
    }
    time = record["time"]?.int
    tooClose = over && record["how"]?.string == "too-close"
  }

  var result: String {
    if !over { return yours ? gameText("Your throw") : gameText("Waiting for the others") }
    if tooClose { return gameText("Too close to call") }
    if let won { return won ? GamesWords.won : GamesWords.lost }
    return GamesWords.played
  }

  /// The line of a finished game; `named`: the badges by the account's own list, for the
  /// end card, which says which they are.
  var payment: String? { payment(named: [:]) }
  func payment(named: [String: String]) -> String? {
    if !over { return nil }
    if old { return gameText("The rules changed after this game began, so it pays no chips.") }
    if checked == false { return gameText("This game could not be counted.") }
    guard let chips else { return gameText("Counting your chips…") }
    var line = chips > 0 ? ChipsWords.paid(chips) : gameText("No chips for this one.")
    let badges = badges ?? []
    let said = badges.compactMap { b in
      named[b.id].map { ChipsWords.badge(ScreenWords.shared.label($0), Badges.levelNames[b.level] ?? b.level) }
    }
    if !badges.isEmpty, said.count == badges.count { return ([line] + said).joined(separator: "\n") }
    if !badges.isEmpty { line += " · " + gameText("New badge levels") + " " + String(badges.count) }
    return line
  }
  /// The same for the end page, which draws the chips and the badges.
  func paid(named: [String: String]) -> ModePaid? {
    guard let said = payment(named: named) else { return nil }
    guard !old, checked != false, let chips else { return ModePaid(words: said) }
    let levels = (badges ?? []).compactMap { b in named[b.id].map { ModePaid.Level(id: b.id, name: $0, level: b.level) } }
    return ModePaid(words: chips > 0 ? nil : gameText("No chips for this one."), chips: chips, badges: levels, said: said)
  }
}

@MainActor final class ModeLedger {
  let launch: ModeLaunch
  let owner: String?
  var signed: Bool { owner != nil && owner == launch.player?.id }
  let sent: SoloRecordings

  /// The games on their way are the app's one list; a test brings its own.
  init(_ launch: ModeLaunch, sent: SoloRecordings = .shared) {
    self.launch = launch
    self.sent = sent
    owner = launch.player?.id
  }

  func page(_ next: String? = nil) async throws -> ([ModeEntry], String?) {
    guard signed, let api = launch.client else { throw PitchError("account-changed") }
    var query = [URLQueryItem(name: "variant", value: launch.variant)]
    if let next { query.append(.init(name: "cursor", value: next)) }
    let raw = try await api.send("account/games", query: query)
    guard signed, let items = raw["games"]?.items else { throw PitchError("account-changed") }
    return (items.compactMap { ModeEntry($0, variant: launch.variant) }, raw["next"]?.string)
  }

  func allowance() async -> String? {
    guard signed, let raw = try? await launch.client?.send("account/chips", query: [.init(name: "variant", value: launch.variant)]),
      signed, raw["variant"]?.string == launch.variant, let balance = raw["balance"]?.int else { return nil }
    var line = gameText("Chips") + " " + ChipsWords.number(balance)
    if let limit = raw["today"]?["of"]?.int, let n = raw["today"]?["paid"]?.int {
      line += " · " + (n < limit ? ChipsWords.left(limit - n) : ChipsWords.down(limit))
    }
    return line
  }

  func reserve(_ game: HandGame) -> SoloRecordings.Game? {
    guard signed, let owner, game.online == nil, let match = finished(game) else { return nil }
    return sent.begin(owner: owner, message: match.game(client: AppleDevice.current.wire).ascii)
  }

  /// The strip a guest's end card shows in the chips' place, or nil for a signed-in player.
  /// The game is kept here for today and goes to whoever signs in (`sendGuestGames`); one
  /// too long to send, or on a shared pitch, promises only the next. An Apple TV keeps none.
  func guest(_ game: HandGame, kept store: GuestBackyardGames = GuestBackyardGames()) -> String? {
    #if os(tvOS)
      return nil
    #else
      guard launch.player == nil, launch.store?.isOn == true else { return nil }
      let next = gameText("Sign in and games like this earn badges.")
      guard game.online == nil, let match = finished(game), let key = match.finalHash else { return next }
      let message = match.game(client: AppleDevice.current.wire).ascii
      guard message.utf8.count <= GuestBackyardGames.messageMost else { return next }
      store.keep(GuestBackyardGame(
        at: Int(Date().timeIntervalSince1970 * 1000), won: match.winner == "A", vs: [], with: [], scene: nil,
        key: key, message: message, variant: launch.variant))
      return gameText("Sign in to keep this game and earn badges.")
    #endif
  }

  /// This mode's game on this device, over and whole.
  private func finished(_ game: HandGame) -> FinishedSoloMatch? {
    guard let mode = game.current?.mode, mode.variant == launch.variant,
      let match = game.save(mode).finishedMatch(), match.complete, let h = match.finalHash,
      h == (try? game.board.engine.hash()), let snap = try? JSONNode.parse(match.start),
      snap["opts"]?["variant"]?.string == launch.variant else { return nil }
    return match
  }

  /// This match's row, once the server has kept it: asked for alone, never by pages of
  /// every game (API.md "What one match paid").
  private func row(_ match: [(String, JS)]) async -> ModeEntry? {
    let body = JS.object([("variant", .string(launch.variant))] + match)
    guard signed, let api = launch.client,
      let raw = try? await api.send("account/games/match", method: "POST", body: body), signed else { return nil }
    return raw["game"].flatMap { ModeEntry($0, variant: launch.variant) }
  }

  func receipt(
    solo: SoloRecordings.Game?, code: String?, n: Int?, showing: () -> Bool,
    found: (ModeEntry) -> Void = { _ in }, waits: [Double] = [3, 6, 10, 15, 22, 35, 60, 120], badgesAfter: Double = 2
  ) async -> ModePaid? {
    guard signed, let api = launch.client else { return nil }
    var id: String?
    if let solo {
      do {
        // a task of its own: HOME ends the wait for the chips, never the game's way there
        let sent = sent, now = launch.player?.id
        let answer = try await Task { try await sent.attempt(solo, current: now, using: api.keptSend()) }.value
        id = answer?["id"]?.string
        if id == nil { return ModePaid(words: gameText("This game could not be counted.")) }
      } catch let error as PitchError where ["variant", "bad-message", "too-big", "bad-variant"].contains(error.code) {
        return ModePaid(words: gameText("This game could not be counted."))
      } catch {
        return ModePaid(words: gameText("Not sent yet. It goes by itself the next time you are here online."))
      }
    }
    let mine: [(String, JS)]
    if let id {
      mine = [("id", .string(id))]
    } else if let code, let n {
      mine = [("pitch", .string(code)), ("n", .int(n))]
    } else {
      return nil
    }
    var elapsed = 0.0
    for wait in waits {
      guard signed && showing() else { return nil }
      try? await Task.sleep(for: .seconds(wait - elapsed))
      elapsed = wait
      guard signed && showing() && !Task.isCancelled else { return nil }
      guard var row = await row(mine), row.old || row.chips != nil || row.checked == false else { continue }
      // the player may have left or begun another game while the answer was on its way
      guard signed && showing() && !Task.isCancelled else { return nil }
      found(row)
      // the balance and the badges kept from before this game are out of date
      api.forgetKept()
      if row.chips != nil, row.badges == nil {
        try? await Task.sleep(for: .seconds(badgesAfter))
        guard signed && showing() && !Task.isCancelled else { return nil }
        row = await self.row(mine) ?? row
      }
      guard row.badges?.isEmpty == false, let groups = try? await api.modeBadges() else { return row.paid(named: [:]) }
      guard signed && showing() else { return nil }
      let names = groups.flatMap(\.badges).map { ($0.id, $0.name) }
      return row.paid(named: Dictionary(names, uniquingKeysWith: { a, _ in a }))
    }
    return ModePaid(words: gameText("Not counted yet. Any chips it pays go on your account."))
  }
}
