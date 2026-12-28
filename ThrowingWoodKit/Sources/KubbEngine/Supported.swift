// Written by scripts/vendor-engine.sh sync from its OLDER (never by hand): the older
// engine this build carries beside the newest, by major.minor (docs/ENGINES.md).
extension Engine {
  static let supportedOlder: [String] = []
  static let developmentMinor: String? = nil
  /// The engine CKubbPhysics was made from, and that C's hash in its engine.json.
  static let physicsVersion = "4.3.4"
  static let physicsHash = "8d64b2a7ba23e0f781ba0bee9a4c90d74f009fbc6367e2544ea69e86027cc172"
}
