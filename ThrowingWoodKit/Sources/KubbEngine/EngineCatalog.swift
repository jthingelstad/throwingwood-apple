import Foundation

/// The engines a build carries, by major.minor, newest first, and where each one's folder
/// is (docs/ENGINES.md). The app's is `bundled`: this release's engine in the bundle's
/// `Engine/`, and the previous release's in `Engines/<major.minor>/` while `OLDER` in
/// scripts/vendor-engine.sh names it (Jamie, 2026-12-08: "the Apple apps carry their own
/// release's engine and the previous release's"). A test makes its own from folders it
/// writes (a second engine made at test time), so the app's list is never changed.
public struct EngineCatalog: Sendable {
  /// The newest engine's folder: what solo, practice, watch and a new pitch play on.
  public let newestDirectory: URL
  /// The newest engine's major.minor.
  public let newest: String
  /// Each older engine's folder, by major.minor.
  public let older: [String: URL]
  /// Every carried major.minor, newest first.
  public let carried: [String]
  /// Every carried engine's full version, newest first, as its engine.json names it.
  public let versions: [String]

  /// The newest engine in `newest`, and the older ones in `older` (major.minor to folder).
  /// An older folder is carried only when its engine.json names that major.minor, below
  /// the newest's; anything else is left out, never guessed at.
  public init(newest: URL, older: [String: URL] = [:]) {
    newestDirectory = newest
    let top = (try? Engine.manifest(in: newest)).map(\.version)
    self.newest = Engine.majorMinor(top) ?? ""
    var kept: [String: URL] = [:]
    var full: [String: String] = [:]
    for (mm, dir) in older where mm != self.newest {
      guard let m = try? Engine.manifest(in: dir), Engine.majorMinor(m.version) == mm,
        Self.isBefore(mm, self.newest)
      else { continue }
      kept[mm] = dir
      full[mm] = m.version
    }
    self.older = kept
    let olderFirst = kept.keys.sorted { Self.isBefore($1, $0) }
    carried = (self.newest.isEmpty ? [] : [self.newest]) + olderFirst
    versions = (top.map { [$0] } ?? []) + olderFirst.compactMap { full[$0] }
  }

  /// The folder of the carried engine of major.minor `minor`; `EngineError.notCarried`
  /// for any other.
  public func directory(minor: String) throws -> URL {
    if minor == newest, !newest.isEmpty { return newestDirectory }
    guard let dir = older[minor] else { throw EngineError.notCarried(minor) }
    return dir
  }

  /// Whether this catalog carries the major.minor of `version` ("1.13", "1.13.10").
  public func carries(_ version: String?) -> Bool {
    Engine.majorMinor(version).map(carried.contains) ?? false
  }

  /// `a` is an older major.minor than `b` ("1.9" before "1.13").
  static func isBefore(_ a: String, _ b: String) -> Bool {
    a.compare(b, options: .numeric) == .orderedAscending
  }

  /// The app's engines: the bundle's `Engine/`, and each older folder in `Engines/` that
  /// `supportedOlder` (Supported.swift, written by the vendor script from `OLDER`) names.
  /// A folder the bundle holds beyond that is a stale build's (SwiftPM leaves a resource
  /// folder Package.swift no longer copies) and is never carried.
  private static let compatible: EngineCatalog = {
    guard let dir = Bundle.module.url(forResource: "Engine", withExtension: nil) else {
      return EngineCatalog(newest: URL(fileURLWithPath: "/nonexistent"))
    }
    let older = Engine.bundledOlder.filter { Engine.supportedOlder.contains($0.key) }
    return EngineCatalog(newest: dir, older: older)
  }()
}

extension EngineCatalog {
  /// Select once for the entire product, including the share, replay,
  /// observer and lobby readers. An embedded legacy product keeps 3.x.
  public static let bundled: EngineCatalog = {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    guard version?.hasPrefix("4.") == true else { return compatible }
    return (try? development()) ?? EngineCatalog(newest: URL(fileURLWithPath: "/nonexistent"))
  }()

  /// The 4.x shelf. Keep all three tags in their existing resource paths.
  public static func development() throws -> EngineCatalog {
    guard let minor = Engine.developmentMinor, let directory = Engine.bundledOlder[minor],
      try Engine.majorMinor(Engine.manifest(in: directory).version) == minor
    else { throw EngineError.missingSources("development engine") }
    var kept = compatible.older
    kept[compatible.newest] = compatible.newestDirectory
    return EngineCatalog(newest: directory, older: kept)
  }
}
