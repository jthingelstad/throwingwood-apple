/// The race hall's colours. Scene colours come only from the engine (AGENTS.md); Jamie approved
/// this one file as an exception for 4.0 on 2026-12-24. They move into kubb-engine after 4.0.
/// Add nothing else here: every other scene, piece and pitch colour stays the engine's.
///
/// The web keeps these in its own mode code, and each value is taken from there:
/// src/modes/speed/hall.js (HALL) and src/modes/speed/speedway.js (PAINT) in
/// throwingwood-web at d0d24381.
enum SpeedwayColors {
  // hall.js, HALL
  static let glass = 0x7dbbcb, far = 0x3f8ba5, cloud = 0xd5e9e4, bar = 0x2f6680
  static let steel = 0x1f4761, steelDark = 0x0f3044, wall = 0x4a7c8f, cream = 0xf3e5be, foot = 0x204664
  static let chequer = (light: 0xfff6de, dark: 0x1c2d3e)
  static let rail = 0xe74928, banner = 0xf4af21, floor = 0xb9854f, bay = 0x3f7893
  // speedway.js, PAINT
  static let turf = 0x78c25a, turfStripe = 0x6db650, floorLine = 0xffffff
  static let board = 0x192e40, digits = 0xffd23f
  /// In the order lanes are handed out: yours, theirs, then the rest.
  static let lanes = [0xffd23f, 0x3b82f6, 0xf25c54, 0x2bb673, 0xb07cf0]
  static let bulb = (off: 0x3a3631, red: 0xff5a4e, green: 0x38d987)

  static func lane(_ n: Int) -> Int { lanes[n == 0 ? 0 : n == 1 ? 1 : n == -1 ? 2 : n == 2 ? 3 : 4] }
  static func hall(_ part: SpeedwayHall.Part) -> Int {
    switch part {
    case .glass: glass
    case .cloud: cloud
    case .far: far
    case .bar: bar
    case .wall: wall
    case .steel: steel
    case .steelDark: steelDark
    case .banner: banner
    case .foot: foot
    case .light: chequer.light
    case .ink: chequer.dark
    case .rail: rail
    }
  }
}
