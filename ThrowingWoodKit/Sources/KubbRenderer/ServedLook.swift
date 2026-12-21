import Foundation
import KubbEngine
import KubbPitch

/// How the game looks, served (engine 1.13.12, `look.apply`; kubb-engine docs/SESSION.md
/// "Look", docs/CLIENTS.md "1.13.12"; the web's docs/VERSIONS.md "/look.json", "What the
/// Apple apps mirror"). The scenes' colours, the kubb sets' paint and the pieces' wood,
/// crown, Night and Techno colours come from the engine that answers `wood.palette`,
/// `wood.sets` and `wood.piece` (WoodEngine); the site can recolour them without a release
/// by serving a look that engine takes.
///
/// The last good look is kept on the device and given to that engine as it is made, before
/// anything reads a colour (ScenePalette, Paint and the pieces read them once a launch), so
/// a look fetched now is drawn from the next launch. A kept look the engine refuses (one
/// from a newer engine, with a scene, set or key this one lacks) is dropped, and the
/// bundled look holds, whole: the engine takes a look whole or not at all. Nothing is shown
/// either way. Paint only: no physics, rule, golden hash or replay reads it.
public enum ServedLook {
  /// The kept look, given to a wood engine just made (`look.apply`). Its hash, or nil when
  /// there is none or the engine refused it (then it is dropped).
  @discardableResult static func adopt(_ engine: Engine, store: UserDefaults) -> String? {
    guard let text = store.string(forKey: LookCheck.keptKey) else { return nil }
    guard let answer = ask(engine, "look.apply", text), answer["ok"] as? Bool == true else {
      store.removeObject(forKey: LookCheck.keptKey)
      return nil
    }
    return answer["hash"] as? String
  }

  /// Whether the engine would take this look (`look.check`, which changes nothing).
  static func takes(_ text: String, on wood: WoodEngine = .shared) -> Bool {
    guard let json = try? wood.call("look.check", ["look": text]),
      let answer = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    else { return false }
    return answer["ok"] as? Bool == true
  }

  private static func ask(_ engine: Engine, _ method: String, _ text: String) -> [String: Any]? {
    guard let args = try? JSONSerialization.data(withJSONObject: ["look": text]),
      let json = try? engine.call(method, json: String(decoding: args, as: UTF8.self))
    else { return nil }
    return try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
  }
}

extension LookCheck {
  /// The app's, one for every screen model: a fetched look is kept when the wood engine
  /// would take it.
  public static let shared = LookCheck(takes: { ServedLook.takes($0) })
}
