import Foundation
import KubbPitch

#if canImport(UIKit)
  import UIKit
#endif

// Version 2 of an error report (the web's backend/api/API.md "An error report", "Version 2";
// Jamie, 2026-12-18: "make sure the error reports have enough information for Claude to be
// able to investigate and work on it"): the moment (`context`), the last crumbs
// (`ErrorCrumbs`) and the match it happened in (`game`), with every team's and player's
// name, player id and member id a placeholder, so the kept report alone replays to the
// error. The web's src/net/error-detail.js is the reference and the api's check: a part
// that is not as it says is dropped there, so nothing here sends one.

/// What the app adds to an error report at the moment it is made.
public struct ErrorDetail {
  /// `context`'s fields from the game (phase, need, side, turn, actions, level, scene,
  /// settings, screen, conn); the device's are added by `ErrorContext.device`.
  public var context: [(String, JS)]
  /// The match, every name a placeholder (`ErrorGame.match`), or nil.
  public var game: JS?

  public init(context: [(String, JS)] = [], game: JS? = nil) {
    self.context = context
    self.game = game
  }
}

public enum ErrorContext {
  public static let levels: Set<String> = ["kid", "beginner", "club", "pro"]

  /// Whether `v` is one of the short lower-case tokens a context field or setting takes.
  public static func isLower(_ v: String) -> Bool { v.wholeMatch(of: /[a-z0-9_.\-]{1,24}/) != nil }
  /// The match's tags for a report's context (the web's API.md "An error report",
  /// `pitchTag` and `gameTag`): each only in its one form, `#` and 8 capitals. Never a
  /// player's tag. The iPhone and iPad send them; the TV and Vision Pro never call this,
  /// so their manifests' "not linked" holds (docs/DISTRIBUTION.md, "error reports and
  /// match tags").
  public static func matchTags(pitch: String?, game: String?) -> [(String, JS)] {
    var out: [(String, JS)] = []
    for (key, tag) in [("pitchTag", pitch), ("gameTag", game)] {
      if let tag, Tags.read(tag) == tag { out.append((key, .string(tag))) }
    }
    return out
  }

  /// When the app started, as near as the kit knows (the first error report or crumb).
  nonisolated(unsafe) static var launch = Date()
  @MainActor static var started = false

  /// Called once as the app starts (from `CrashReports.start`): `since` counts from here,
  /// and the app going to the background and back, and the OS's memory warnings, become
  /// crumbs.
  @MainActor public static func start() {
    guard !started else { return }
    started = true
    launch = Date()
    #if canImport(UIKit)
      let center = NotificationCenter.default
      let crumbs = ErrorCrumbs.shared
      _ = center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
        crumbs.add("page", "hidden")
      }
      _ = center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in
        crumbs.add("page", "visible")
      }
      _ = center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { _ in
        crumbs.add("page", "memory")
      }
    #endif
  }

  /// The device's part of the context: time since launch, whether the app is in the
  /// background, the OS's version (major.minor), the device's class (never its model), its
  /// memory in GB and the OS's last memory warning.
  @MainActor public static func device(now: Date = Date()) -> [(String, JS)] {
    var out: [(String, JS)] = [("since", .int(max(0, Int(now.timeIntervalSince(launch) * 1000))))]
    #if canImport(UIKit)
      #if !os(watchOS)
        out.append(("hidden", .bool(UIApplication.shared.applicationState != .active)))
      #endif
      let device: String
      switch UIDevice.current.userInterfaceIdiom {
      case .phone: device = "phone"
      case .pad, .mac: device = "tablet"
      case .tv: device = "tv"
      case .vision: device = "vision"
      default: device = "other"
      }
      out.append(("device", .string(device)))
    #endif
    let os = ProcessInfo.processInfo.operatingSystemVersion
    out.append(("osVersion", .string("\(os.majorVersion).\(os.minorVersion)")))
    let gb = Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded())
    if gb > 0, gb <= 4096 { out.append(("memory", .int(gb))) }
    if let p = ErrorCrumbs.shared.pressure { out.append(("pressure", .string(p))) }
    return out
  }
}

/// The match as an error report carries it: the web's `placeholderGame`
/// (src/net/error-detail.js), the same placeholders and the same cuts.
public enum ErrorGame {
  /// The game, as JSON (ASCII), at most this many bytes.
  public static let maxBytes = 180 * 1024
  public static let maxActions = 4000

  /// The teams in a snapshot: its options' and its game's.
  static func teams(_ snap: JSONNode) -> [JSONNode] {
    [snap["opts"]?["teams"], snap["save"]?["game"]?["teams"]].compactMap { $0 }
  }

  static func placeId(_ side: String, _ i: Int) -> String {
    let letters = Array("abcdefghijklmnopqrstuvwxyz")
    let tail = i < 26 ? String(letters[i]) : String(letters[min(25, i / 26 - 1)]) + String(letters[i % 26])
    return "p\(side.lowercased())\(tail)"
  }

  /// The swaps for the names, ids and member ids in these snapshots: [original, placeholder]:
  /// a side's team "Team A", its players "Player A1", ..., their ids "paa", "pab", ..., and
  /// each member id "member1", ....
  public static func swaps(_ snapshots: [String]) -> [(String, String)] {
    var names: [(String, String)] = []
    var ids: [(String, String)] = []
    var keys: [(String, String)] = []
    func has(_ list: [(String, String)], _ k: String) -> Bool { list.contains { $0.0 == k } }
    for text in snapshots {
      guard let snap = try? JSONNode.parse(text) else { continue }
      for teams in teams(snap) {
        for side in ["A", "B"] {
          guard let team = teams[side] else { continue }
          if let n = team["name"]?.string, !has(names, n) { names.append((n, "Team \(side)")) }
          for (i, p) in (team["players"]?.items ?? []).enumerated() {
            if let n = p["name"]?.string, !has(names, n) { names.append((n, "Player \(side)\(i + 1)")) }
            if let id = p["id"]?.string, !has(ids, id) { ids.append((id, placeId(side, i))) }
            if let k = p["key"]?.string, !has(keys, k) { keys.append((k, "member\(keys.count + 1)")) }
          }
        }
      }
    }
    return (names + ids + keys).filter { $0.0 != $0.1 }
  }

  /// Where the engine's JSON holds a player's name or id (its snapshot, and
  /// session/namecheck.lua for the log): a whole string under one of these keys, or in a
  /// list under one; and the keys of these objects, which are player ids. Anywhere else a
  /// string that equals an id is the engine's own word (a player typed "Turn" has the id
  /// `turn`, and the snapshot a `turn` of its own: Codex on #339), so it is never swapped
  /// there; the leak check then cuts that part rather than send one that no longer
  /// restores. The web's `swapTokens` (src/net/error-detail.js) is the same.
  static let identityValues: Set<String> = [
    "id", "key", "name", "player", "inkaster", "lastThrower", "lastTosser", "inkBy", "ids", "deal", "inkastOrder",
  ]
  static let identityObjects: Set<String> = ["inkast", "inkastAt"]

  /// ASCII JSON text with every name, player id and member id swapped for its placeholder
  /// where the engine keeps one (`identityValues`, `identityObjects`), and each name standing
  /// as a whole word inside any other string (a line of the score sheet: "Oak Owls resigned:
  /// Mighty Moose wins"). Nothing else is touched: numbers keep their text, so the hash holds.
  public static func swapTokens(_ text: String, _ swaps: [(String, String)]) -> String {
    let src = Array(ASCIIJSON.asciify(text).utf8)
    let ordered = swaps.sorted { $0.0.count > $1.0.count }
    var exact: [String: String] = [:]
    for (from, to) in ordered where exact[ASCIIJSON.quote(from)] == nil {
      exact[ASCIIJSON.quote(from)] = ASCIIJSON.quote(to)
    }
    let inner: [(NSRegularExpression, String)] = ordered.filter {
      $0.0.count >= 2 && $0.1.wholeMatch(of: /Team [AB]|Player [AB]\d{1,2}/) != nil
    }.compactMap { from, to in
      let f = String(ASCIIJSON.quote(from).dropFirst().dropLast())
      let t = String(ASCIIJSON.quote(to).dropFirst().dropLast())
      guard
        let re = try? NSRegularExpression(
          pattern: "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: f) + "(?![\\p{L}\\p{N}_])")
      else { return nil }
      return (re, NSRegularExpression.escapedTemplate(for: t))
    }
    func words(_ lit: String) -> String {
      var lit = lit
      for (re, t) in inner {
        lit = re.stringByReplacingMatches(in: lit, range: NSRange(location: 0, length: (lit as NSString).length), withTemplate: t)
      }
      return lit
    }
    struct Frame {
      var obj: Bool
      var at: String?
      var key: String?
      var wantKey: Bool
    }
    func under(_ f: Frame?) -> String? {
      guard let f else { return nil }
      return f.obj ? f.key : f.at
    }
    var stack: [Frame] = []
    var out: [UInt8] = []
    out.reserveCapacity(src.count + 64)
    var i = 0
    while i < src.count {
      let c = src[i]
      if c == 0x22 {  // a string, a key or a value
        var j = i + 1
        while j < src.count, src[j] != 0x22 { j += src[j] == 0x5C ? 2 : 1 }
        let end = min(j, src.count - 1)
        let raw = String(decoding: src[i...end], as: UTF8.self)
        if var top = stack.last, top.obj, top.wantKey {
          let isId = top.at.map(identityObjects.contains) ?? false
          out += (isId ? exact[raw] ?? raw : raw).utf8
          top.key =
            raw.contains("\\")
            ? (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) as? String
            : String(raw.dropFirst().dropLast())
          top.wantKey = false
          stack[stack.count - 1] = top
        } else if let u = under(stack.last), identityValues.contains(u), let to = exact[raw] {
          out += to.utf8
        } else {
          out += (inner.isEmpty ? raw : words(raw)).utf8
        }
        i = end + 1
        continue
      }
      switch c {
      case 0x7B, 0x5B:  // { [
        stack.append(Frame(obj: c == 0x7B, at: under(stack.last), key: nil, wantKey: c == 0x7B))
      case 0x7D, 0x5D:  // } ]
        _ = stack.popLast()
      case 0x2C:  // ,
        if stack.last?.obj == true { stack[stack.count - 1].wantKey = true }
      default: break
      }
      out.append(c)
      i += 1
    }
    return String(decoding: out, as: UTF8.self)
  }

  /// Every string in JSON text, keys too, as parsed.
  static func strings(_ text: String) -> [String] {
    guard let value = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) else {
      return [text]
    }
    var out: [String] = []
    func walk(_ x: Any) {
      if let s = x as? String {
        out.append(s)
      } else if let a = x as? [Any] {
        a.forEach(walk)
      } else if let d = x as? [String: Any] {
        for (k, v) in d {
          out.append(k)
          walk(v)
        }
      }
    }
    walk(value)
    return out
  }

  /// Whether an original name or id is still in the text as a word, in any case.
  public static func leaks(_ text: String, _ swaps: [(String, String)]) -> Bool {
    let res = swaps.filter { $0.0.count >= 2 }.compactMap {
      try? NSRegularExpression(
        pattern: "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: $0.0) + "(?![\\p{L}\\p{N}_])",
        options: [.caseInsensitive])
    }
    guard !res.isEmpty else { return false }
    return strings(text).contains { s in
      res.contains { $0.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
    }
  }

  /// A match as an error report's `game`: its engine, the snapshot at the error (`now`), and
  /// its start with every action since, all with placeholders. A part that still holds a
  /// name is left out and listed in `cut`; over `maxBytes` start and actions go first, then
  /// now. Nil when nothing is left to send.
  public static func match(start: String?, actions: [JSONText], now: String?, engine: String?) -> JS? {
    guard start != nil || now != nil else { return nil }
    let sw = swaps([start, now].compactMap { $0 })
    var cut: [String] = []
    func put(_ text: String?, _ key: String) -> String? {
      guard let text else { return nil }
      let out = swapTokens(text, sw)
      if leaks(out, sw) {
        cut.append("\(key)-names")
        return nil
      }
      return out
    }
    let nowOut = put(now, "now")
    var startOut = put(start, "start")
    var actionsOut: [JSONText]?
    if startOut != nil {
      let list = "[" + actions.map { ASCIIJSON.asciify($0.text) }.joined(separator: ",") + "]"
      let out = swapTokens(list, sw)
      if actions.count > maxActions || leaks(out, sw) {
        startOut = nil
        cut.append("actions")
      } else if let parsed = try? JSONNode.parse(out) {
        actionsOut = parsed.items.map(\.raw)
      } else {
        startOut = nil
        cut.append("actions")
      }
    }
    func assemble() -> JS {
      var g: [(String, JS)] = [("kind", .string("match"))]
      if let engine, engine.wholeMatch(of: /[a-z0-9.+\-]{1,64}/) != nil { g.append(("engine", .string(engine))) }
      if let nowOut { g.append(("now", .string(nowOut))) }
      if let startOut, let actionsOut {
        g.append(("start", .string(startOut)))
        g.append(("actions", .array(actionsOut.map { .raw($0) })))
      }
      if !cut.isEmpty { g.append(("cut", .array(cut.map { .string($0) }))) }
      return .object(g)
    }
    var game = assemble()
    if game.ascii.utf8.count > maxBytes, startOut != nil {
      startOut = nil
      cut.append("start-size")
      game = assemble()
    }
    if game.ascii.utf8.count > maxBytes {
      return nil
    }
    if nowOut == nil, startOut == nil { return nil }
    return game
  }
}

extension PitchSession {
  /// The match's part of an error report: the moment (phase, need, side, turn, actions so
  /// far, scene and settings from its options) and the match with placeholders.
  public func errorDetail() -> ErrorDetail {
    var context: [(String, JS)] = []
    let phase = playing ? "play" : (need?.kind == "throw" ? "aim" : (need?.kind ?? "idle"))
    if ErrorContext.isLower(phase) { context.append(("phase", .string(phase))) }
    if let kind = need?.kind, ErrorContext.isLower(kind) { context.append(("need", .string(kind))) }
    if let side = need?.side, side == "A" || side == "B" { context.append(("side", .string(side))) }
    if let turn = need?.turn, (0...9999).contains(turn) { context.append(("turn", .int(turn))) }
    guard trail.start != nil else { return ErrorDetail(context: context) }
    context.append(("actions", .int(trail.actions.count)))
    let now = trail.now ?? (try? engine.call("snapshot"))
    if let now, let opts = (try? JSONNode.parse(now))?["opts"] {
      if let scene = opts["scene"]?.string, ErrorContext.isLower(scene) { context.append(("scene", .string(scene))) }
      var settings: [(String, JS)] = []
      for k in ["raising", "wind", "surface", "set", "opening", "maxTurns"] {
        guard let v = opts[k] else { continue }
        if let s = v.string, ErrorContext.isLower(s) {
          settings.append((k, .string(s)))
        } else if let n = v.int {
          settings.append((k, .int(n)))
        }
      }
      if !settings.isEmpty { context.append(("settings", .object(settings))) }
    }
    let game = ErrorGame.match(start: trail.start, actions: trail.actions, now: now, engine: engine.engineVersion)
    return ErrorDetail(context: context, game: game)
  }
}
