import Foundation
import Testing

@_spi(Testing) @testable import KubbEngine

/// The engines a build carries (docs/ENGINES.md): this release's and the previous
/// release's. A second is also made at test time, the newest's Lua under the version one
/// minor below (`EngineCatalog.withOlderCopy`), standing in for the bundle's older one.
@Suite struct EngineCatalogTests {
  func temporary() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "engine-catalog-\(UUID().uuidString)")
  }

  @Test func theBundleCarriesTheNewestAndWhatOlderNames() {
    let bundled = EngineCatalog.bundled
    #expect(bundled.carried == [Engine.newest] + Engine.supportedOlder)
    #expect(bundled.versions.count == bundled.carried.count)
    #expect(Engine.carried == bundled.carried && Engine.carriedVersions == bundled.versions)
  }

  @Test func anOlderEngineIsCarriedBesideTheNewestAndStartsOnItsOwn() throws {
    let dir = temporary()
    defer { try? FileManager.default.removeItem(at: dir) }
    let catalog = try EngineCatalog.withOlderCopy(in: dir)
    let old = try #require(catalog.carried.last)
    #expect(catalog.carried == [Engine.newest, old] && old != Engine.newest)
    #expect(EngineCatalog.isBefore(old, Engine.newest))
    #expect(catalog.versions == [Engine.carriedVersions[0], old + ".9"])
    #expect(catalog.carries(old + ".9") && catalog.carries(Engine.newest) && !catalog.carries("0.9"))
    let older = try Engine(minor: old, appVersion: testAppVersion, catalog: catalog)
    #expect(older.minor == old && older.engineVersion == old + ".9")
    let newest = try Engine(minor: nil, appVersion: testAppVersion, catalog: catalog)
    #expect(newest.minor == Engine.newest)
    #expect(throws: EngineError.notCarried("0.9")) { try Engine(minor: "0.9", appVersion: testAppVersion, catalog: catalog) }
    // the bundle's own list is untouched
    #expect(Engine.carried == [Engine.newest] + Engine.supportedOlder)
    // the bundle plays the made-up minor only if it carries that minor itself (app 3.3
    // carries 3.2, the minor the copy is made under); the test's copy is not the bundle's
    if Engine.supportedOlder.contains(old) {
      #expect(try Engine(minor: old, appVersion: testAppVersion).engineVersion != old + ".9")
    } else {
      #expect(throws: EngineError.notCarried(old)) { try Engine(minor: old, appVersion: testAppVersion) }
    }
  }

  /// An older folder is carried only under its own major.minor, below the newest: a folder
  /// named for another minor, or one newer than the newest, is never guessed at.
  @Test func anOlderFolderIsCarriedOnlyUnderItsOwnMinorBelowTheNewest() throws {
    let dir = temporary()
    defer { try? FileManager.default.removeItem(at: dir) }
    let made = try EngineCatalog.withOlderCopy(in: dir)
    let old = try #require(made.carried.last)
    let folder = try made.directory(minor: old)
    let misnamed = EngineCatalog(newest: made.newestDirectory, older: ["0.1": folder])
    #expect(misnamed.carried == [Engine.newest])
    let parts = Engine.newest.split(separator: ".").compactMap { Int($0) }
    let newer = try EngineCatalog.withOlderCopy(in: dir, version: "\(parts[0]).\(parts[1] + 1).0")
    #expect(newer.carried == [Engine.newest])
    let same = EngineCatalog(newest: made.newestDirectory, older: [Engine.newest: made.newestDirectory])
    #expect(same.carried == [Engine.newest])
  }
}
