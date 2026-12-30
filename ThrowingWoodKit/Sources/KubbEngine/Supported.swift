// Written by scripts/vendor-engine.sh sync from its OLDER (never by hand): the older
// engine this build carries beside the newest, by major.minor (docs/ENGINES.md).
extension Engine {
  static let supportedOlder: [String] = []
  static let developmentMinor: String? = nil
  /// The engine CKubbPhysics was made from, and that C's hash in its engine.json.
  static let physicsVersion = "4.3.5"
  static let physicsHash = "eabff7475c40d24b69c62eab06e63bfd81f22c1a16f56350ec3c46a8ed887832"
}
