import Testing

// scripts/ci.py reads these tags from each suite's @Suite(.tags(...)) to plan the kit's
// CI runs: a tag here replaces a hand-kept list of suite names there.
extension Tag {
  /// Runs on every pull request that compiles the kit, whatever it changes.
  @Tag static var everyChange: Self
  /// Plays whole matches through the pitch layers: the slowest, main-actor-heavy part
  /// of the kit.
  @Tag static var fullMatch: Self
}
