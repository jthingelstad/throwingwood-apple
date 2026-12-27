// Written by scripts/vendor-engine.sh sync from its OLDER (never by hand): the older
// engine this build carries beside the newest, by major.minor (docs/ENGINES.md).
extension Engine {
  static let supportedOlder: [String] = []
  static let developmentMinor: String? = nil
  /// The engine CKubbPhysics was made from, and that C's hash in its engine.json.
  static let physicsVersion = "4.1.8"
  static let physicsHash = "509c3763660a462778bb210cf6d2ca4fc78b42b847b041924f157493a1a48ac8"
}
