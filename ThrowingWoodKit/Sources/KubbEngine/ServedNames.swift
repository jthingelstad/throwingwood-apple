import Foundation

/// A newer release's name words, given to every engine state (engine 1.13.11,
/// `names.extend`; kubb-engine docs/NAMES.md "Words from the host", docs/CLIENTS.md
/// "1.13.11"; the web's docs/VERSIONS.md "/names-words.json"). With them the checks
/// (`names.valid`, `make`, `check`, the strict `restore` and `replayLoad`) take a name a
/// newer patch's words made; generation (`names.roll`, the pickers) keeps the bundled
/// words. The words come only from the app's HTTPS fetch of the site's file
/// (`NamesWordsCheck`, KubbPitch), never from a pitch, a peer or a match.
///
/// Every session engine is given the text as it starts, on the thread that makes it, before
/// its first call that checks a name (each new Lua state, the older carried engine's too).
/// The engines made on the main thread (the app's pitches, solo matches and lobbies) are
/// also given a newer text when it arrives. An engine made on a queue of its own (the home
/// screen's match) is never called from another thread: it keeps the text it started with,
/// and its next engine takes the newer one (an engine is not thread safe; Codex on #192). An engine without the feature `servedNames`
/// is left as it is. A failure keeps the words the engine had, and nothing is shown.
public enum ServedNames {
  /// The text, and the session engines alive, behind one lock.
  private final class Shelf: @unchecked Sendable {
    let lock = NSLock()
    var text: String?
    let engines = NSHashTable<Engine>.weakObjects()
  }
  private static let shelf = Shelf()

  /// The text the engines are given now, or nil (their bundled words).
  public static var text: String? { shelf.lock.withLock { shelf.text } }

  /// A newer text: kept for every engine made from now on and given to those alive. Each
  /// engine takes it or refuses it on its own (a refusal, `ok: false`, changes nothing in
  /// that engine). False when an engine alive refused it: then the text before it is what
  /// engines made from now on are given. Call it where the app's engines are used (the main
  /// actor): an engine is not thread safe.
  @MainActor @discardableResult public static func give(_ text: String?) -> Bool {
    let (before, alive): (String?, [Engine]) = shelf.lock.withLock {
      let before = shelf.text
      guard before != text else { return (before, []) }
      shelf.text = text
      return (before, shelf.engines.allObjects)
    }
    guard let text else { return true }
    var taken = true
    for engine in alive where extend(engine, with: text) == false { taken = false }
    if !taken { shelf.lock.withLock { if shelf.text == text { shelf.text = before } } }
    return taken
  }

  /// A session engine just made: given the text there is, and, made on the main thread,
  /// kept to be given a newer one there.
  static func adopt(_ engine: Engine) {
    let main = Thread.isMainThread
    let text: String? = shelf.lock.withLock {
      if main { shelf.engines.add(engine) }
      return shelf.text
    }
    if let text { extend(engine, with: text) }
  }

  /// `names.extend { words }` on one engine (every carried engine has it). The answer's
  /// `ok`, or nil where the call fails; a failure changes nothing.
  @discardableResult public static func extend(_ engine: Engine, with text: String) -> Bool? {
    guard let args = try? JSONSerialization.data(withJSONObject: ["words": text]),
      let answer = try? engine.call("names.extend", json: String(decoding: args, as: UTF8.self)),
      let node = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any]
    else { return false }
    return node["ok"] as? Bool == true
  }

  /// Back to no text (tests).
  static func reset() { shelf.lock.withLock { shelf.text = nil } }
}
