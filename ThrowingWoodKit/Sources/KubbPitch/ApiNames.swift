import Synchronization

/// The names this app gives the api (the web's backend/api/API.md), in one place so
/// ApiContractTests can hold them to the web's contract (`api` in contract/words.json):
/// the push `platform` a device registers with ("Devices"), and the `client` a shared
/// match or a pitch's report names, one of the api's fronts. Error reports name their own
/// app (`ApplePlatform`: ios, tvos or visionos) as `client` and the device
/// (`AppleDevice`) as `os`, both fronts.
public enum ApiNames {
  /// `PUT account/device`'s `platform`: APNs, from an iPhone or iPad.
  public static let pushPlatform = "ios"
  /// The `client` of a shared match and of a pitch's report.
  public static let client = "ios"
}

/// The device an Apple app runs on, as the api and the pitch server name it (web
/// f6aaa1c7, API.md "Logs", PROTOCOL.md `c`): `ios` an iPhone, `ipados` an iPad, `mac`
/// the Mac app, `tvos` an Apple TV. An error report's `os`, and the `c` of a pitch join
/// and every action. A build from before said `ios` on all three of iPhone, iPad and Mac.
public enum AppleDevice: String, Sendable, CaseIterable {
  case ios, ipados, mac, tvos, visionos

  /// What the build alone says: the Mac app (Mac Catalyst), the Apple TV, the Vision Pro,
  /// else an iPhone, until the app says at launch that it is on an iPad (`current`).
  public static var built: AppleDevice {
    #if os(tvOS)
      .tvos
    #elseif os(visionOS)
      .visionos
    #elseif targetEnvironment(macCatalyst)
      .mac
    #else
      .ios
    #endif
  }

  private static let told = Mutex<AppleDevice?>(nil)
  /// This device: what the app said at launch (UIKit's idiom, read on the main actor:
  /// an iPad, or an iPhone app on a Mac), else `built`.
  public static var current: AppleDevice {
    get { told.withLock { $0 } ?? built }
    set { told.withLock { $0 = newValue } }
  }

  /// The pitch wire's `c`: the device. The Vision Pro keeps the `ios` it has always sent
  /// (visionOS is frozen, 2026-12-21).
  public var wire: String { self == .visionos ? ApiNames.client : rawValue }
}
