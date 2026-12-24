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
  let badges: Int?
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
    badges = record["badges"]?.items.count
    time = record["time"]?.int
    tooClose = over && record["how"]?.string == "too-close"
  }

  var result: String {
    if !over { return yours ? gameText("Your throw") : gameText("Waiting for the others") }
    if tooClose { return gameText("Too close to call") }
    if let won { return won ? GamesWords.won : GamesWords.lost }
    return GamesWords.played
  }

  var payment: String? {
    if !over { return nil }
    if old { return gameText("The rules changed after this game began, so it pays no chips.") }
    if checked == false { return gameText("This game could not be counted.") }
    guard let chips else { return gameText("Counting your chips…") }
    var line = chips > 0 ? ChipsWords.paid(chips) : gameText("No chips for this one.")
    if let badges, badges > 0 { line += " · " + gameText("New badge levels") + " " + String(badges) }
    return line
  }
}

@MainActor final class ModeLedger {
  let launch: ModeLaunch
  let owner: String?
  var signed: Bool { owner != nil && owner == launch.player?.id }
  let sent = SoloRecordings.shared

  init(_ launch: ModeLaunch) {
    self.launch = launch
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
    guard signed, let owner, game.online == nil, let mode = game.current?.mode, mode.variant == launch.variant,
      let match = game.save(mode).finishedMatch(), match.complete, let h = match.finalHash,
      h == (try? game.board.engine.hash()), let snap = try? JSONNode.parse(match.start),
      snap["opts"]?["variant"]?.string == launch.variant else { return nil }
    return sent.begin(owner: owner, message: match.game(client: AppleDevice.current.wire).ascii)
  }

  func receipt(solo: SoloRecordings.Game?, code: String?, n: Int?, showing: () -> Bool,
               found: (ModeEntry) -> Void = { _ in }) async -> String? {
    guard signed, let api = launch.client else { return nil }
    var id: String?
    if let solo {
      do {
        let answer = try await sent.attempt(solo, current: launch.player?.id, using: api.keptSend())
        id = answer?["id"]?.string
        if id == nil { return gameText("This game could not be counted.") }
      } catch let error as PitchError where ["variant", "bad-message", "too-big", "bad-variant"].contains(error.code) {
        return gameText("This game could not be counted.")
      } catch {
        return gameText("Not sent yet. It goes by itself the next time you are here online.")
      }
    }
    guard id != nil || (n != nil && code != nil) else { return nil }
    var elapsed = 0
    for wait in [4, 10, 20, 40, 75, 120] {
      guard signed && showing() else { return nil }
      try? await Task.sleep(for: .seconds(wait - elapsed))
      elapsed = wait
      guard signed && showing() && !Task.isCancelled else { return nil }
      if let (list, _) = try? await page(), let row = list.first(where: {
        id != nil ? $0.id == id : $0.code == code && $0.n == n
      }), row.old || row.chips != nil || row.checked == false {
        // the player may have left or begun another game while the answer was on its way
        guard signed && showing() && !Task.isCancelled else { return nil }
        found(row)
        return row.payment
      }
    }
    return gameText("Not counted yet. Any chips it pays go on your account.")
  }
}
