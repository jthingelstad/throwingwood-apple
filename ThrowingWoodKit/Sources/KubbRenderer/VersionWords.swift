import Foundation
import KubbPitch

/// What the app says when a match or a pitch is on an engine it does not carry. The app
/// carries only the engines we decide to support (docs/ENGINES.md), so a match made on an
/// older one cannot be replayed here, and a pitch plays only when everyone on it shares
/// one. The words are the web's (its src/net/pitch.js, src/net/update-words.js and
/// src/replay/player.js), with "update" where the web says "reload the page", and they
/// never name a version or anyone as at fault.
public enum VersionWords {
  /// A kept match, a finished match or a shared replay made on an engine this build does
  /// not carry: the one sentence, wherever it is opened (the web's OLD_REPLAY).
  public static var oldMatch: String {
    gameText("This match was made on an older version of the game and can no longer be replayed.")
  }

  /// A kept match still in progress made on an engine this build does not carry: it is
  /// continued, not replayed (the web's OLD_SAVE_WORDS, its src/game/solo-save.js).
  public static var oldSave: String {
    gameText("This match was made on an older version of the game and can no longer be continued.")
  }

  /// The sentence for the device's own kept match, refused as old: `oldMatch` for one that
  /// was over (its winner card), `oldSave` for one still in progress. Read from the
  /// snapshot's text alone (`save.game.phase`, which every engine has written), since no
  /// carried engine can open it; anything unreadable counts as in progress.
  public static func oldKept(_ snapshot: String) -> String {
    MatchSave.isOver(snapshot) ? oldMatch : oldSave
  }

  /// The one sentence a player hears when it is this app that is behind (the owner,
  /// 2026-11-28); a line that holds it shows UPDATE (`asksToUpdate`).
  public static var updateToPlay: String { gameText("Update Throwing Wood to keep playing with friends.") }

  /// This device is the one without the pitch's engine.
  public static var needsNewest: String { gameText("This pitch needs the newest version of Throwing Wood. \(updateToPlay)") }

  /// "Ada", "Ada and Bo", "Ada, Bo and Cy" (the web's namesLine).
  public static func names(_ names: [String]) -> String {
    guard names.count > 1 else { return names.first ?? "" }
    return names.dropLast().joined(separator: ", ") + gameText(" and ") + names.last!
  }

  /// Players on an older version than this app's, said kindly (the web's
  /// src/net/update-words.js, its docs/VERSIONS.md "What a pitch says"): the host hears
  /// who, by the names the lobby shows; everyone else that a player needs to update.
  public static func older(_ who: [String], host: Bool) -> String {
    host ? hostLine(who) : someone(who.count)
  }
  /// The host's line: who needs to update before the pitch can start.
  public static func hostLine(_ who: [String]) -> String {
    gameText("\(names(who)) \(who.count > 1 ? gameText("need") : gameText("needs")) to update Throwing Wood before this pitch can start.")
  }
  /// Everyone else's: nobody named.
  public static func someone(_ count: Int) -> String {
    count > 1
      ? gameText("Some players here need to update Throwing Wood before this pitch can start.")
      : gameText("A player here needs to update Throwing Wood before this pitch can start.")
  }

  /// Players on a newer version than this app's, while this device has the pitch's
  /// engine: this app updates, or they watch.
  public static func newer(_ who: [String]) -> String {
    let n = names(who)
    return
      gameText("\(n) \(who.count > 1 ? gameText("have") : gameText("has")) a newer version of Throwing Wood than this app. \(updateToPlay) Until then, \(n) can watch.")
  }

  /// START refused by the engine's own check (players naming another engine): the host's.
  public static func another(_ who: [String]) -> String { hostLine(who) }

  /// The lobby's line for a room with no engine its host and players all carry: who
  /// stands in the way and what to do. `missing` (the engine's `engineFor`: those without
  /// the engine most share, and those naming none) may hold `you`; `players` are the
  /// others who count (seated, or the host); `isNewer` says a member's newest engine is
  /// newer than this build's (anyone naming none is older); `host`, this device hosts.
  public static func lobby(
    missing: [String], you: String, players: [String], host: Bool = false, isNewer: (String) -> Bool,
    name: (String) -> String
  ) -> String {
    var ids: [String] = []
    for id in missing where !ids.contains(id) { ids.append(id) }
    if ids.contains(you) {
      // this device is the odd one out: it updates, or (the others being older) they do
      if players.isEmpty || players.contains(where: isNewer) { return needsNewest }
      return older(players.map(name), host: host)
    }
    let newerIDs = ids.filter(isNewer)
    let olderIDs = ids.filter { !isNewer($0) }
    var lines: [String] = []
    if !olderIDs.isEmpty { lines.append(older(olderIDs.map(name), host: host)) }
    if !newerIDs.isEmpty { lines.append(newer(newerIDs.map(name))) }
    return lines.isEmpty ? needsNewest : lines.joined(separator: " ")
  }

  /// A line that asks this app's player to update, so it shows UPDATE beside it.
  public static func asksToUpdate(_ line: String?) -> Bool { line?.contains(updateToPlay) ?? false }

  /// The card over a pitch whose match (or host) this app cannot play: a title and one
  /// line, with WATCH (and UPDATE where this app is the one behind). `newer`: the pitch
  /// is on a newer version than this app.
  public static func cardTitle(newer: Bool) -> String { newer ? gameText("A newer version") : gameText("An older version") }
  public static func cardText(newer: Bool) -> String {
    newer
      ? gameText("This pitch is playing on a newer version of Throwing Wood. \(updateToPlay)")
      : gameText("This match is on an older version of Throwing Wood, which this app no longer plays. You can watch it, and play the next one once everyone has updated.")
  }
}

/// What the app says from /versions.json (`UpdateState`, docs/ONLINE.md "Telling a player
/// to update"): calm, short, in the app's voice, never a version number.
public enum UpdateWords {
  /// Home's quiet line, with UPDATE (an update is available; never in the way of play).
  public static var available: String { gameText("A new version is out.") }
  /// The card in place of online play (older than the oldest that plays online).
  public static var onlineTitle: String { gameText("Update to play online") }
  public static var onlineText: String {
    gameText("This version of Throwing Wood can no longer play online. \(VersionWords.updateToPlay) You can still play a bot and practice.")
  }
  /// The one card on launch (older than the oldest supported; only if the owner sets it).
  public static var keepTitle: String { gameText("Update to keep playing") }
  public static var keepText: String { gameText("This version of Throwing Wood is too old to play. Update to keep playing.") }
  /// The button: the app's App Store page.
  public static var button: String { gameText("UPDATE") }
  /// VoiceOver's hint on it.
  public static var hint: String { gameText("Opens Throwing Wood in the App Store") }
  /// VoiceOver's name for the announcement's close.
  public static var closeAnnouncement: String { gameText("Close this note") }
}

/// A kept match, a finished match or a shared replay made on an engine this build does
/// not carry (`engine`, its major.minor): `PitchSession.restore` refuses it, changing
/// nothing, and the screen says `VersionWords.oldMatch`.
public struct OldMatch: Error, Equatable {
  public let engine: String
}

/// A kept match or a shared replay holding a name the game did not make (a typed name
/// from before generated names, or a forged one): it is not shown, since its snapshot is
/// hashed and the name cannot be put right; the screen says `NameWords.badMatch`.
public struct BadNamesMatch: Error, Equatable {
  public init() {}
}

/// The words about names (the web's, kubb-engine docs/NAMES.md).
public enum NameWords {
  /// The title of a match whose names the game did not make (the web's notice).
  public static var badMatchTitle: String { gameText("Cannot show this match") }
  /// The web's NAMES_REPLAY.
  public static var badMatch: String { gameText("This match has a name the game did not make, so it cannot be shown.") }
  /// The share card's refusal of a name (the server's `why: "name"`, and a name that
  /// does not pass on the card).
  public static var pick: String { gameText("Pick a name for your side.") }
  /// What a lobby or pitch write refused as `bad-name` says (the web's plain error).
  public static var refused: String { gameText("The pitch did not take that. Try again.") }
  /// A side of several players' team name heading in the lobby.
  public static var playsAs: String { gameText("PLAYS AS") }
}
