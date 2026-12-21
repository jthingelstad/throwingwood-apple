import Testing

// scripts/ci.py reads these tags from each suite's @Suite(.tags(...)) to plan the kit's
// CI passes: a tag here replaces a hand-kept list of suite names there.
extension Tag {
  /// Runs on every pull request that compiles the kit, whatever it changes.
  @Tag static var everyChange: Self
  /// Holds live deadlines. The broad CI run starts with these, before whole matches
  /// occupy the main actor longer than their deadlines allow.
  @Tag static var clocked: Self
  /// Plays whole matches through the pitch layers: the slowest, main-actor-heavy part
  /// of the kit. The broad CI run gives them a pass of their own, after the rest.
  @Tag static var fullMatch: Self
}
