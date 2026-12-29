import Foundation
import Testing
@testable import KubbRenderer

/// Each test keeps its games in a folder of its own, so one left on this Mac by the app or by
/// another test never makes a new player a returning one.
struct OwnSaves: SuiteTrait, TestTrait, TestScoping {
  let isRecursive = true

  func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
    let folder = URL.temporaryDirectory.appending(path: "own-saves-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try await ModeLaunch.$testRoot.withValue(folder) { try await function() }
  }
}

extension Trait where Self == OwnSaves {
  static var ownSaves: Self { OwnSaves() }
}
