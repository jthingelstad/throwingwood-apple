import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// The three apps' privacy manifests (`PrivacyInfo.xcprivacy`) against what each does and
/// the App Privacy worksheet (docs/DISTRIBUTION.md): no tracking; the two required-reason
/// categories each app's code and the kit use (UserDefaults for its own settings, `CA92.1`;
/// system boot time for elapsed time on the device, `35F9.1`); and the collected types of
/// each app, every one linked to the user but the anonymous counts' Product Interaction
/// (docs/ANALYTICS.md). The source scan fails when an app starts using an API category it
/// does not declare, so the manifest is changed with it.
@MainActor struct PrivacyManifestTests {
  private static let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

  private func manifest(_ target: String) throws -> [String: Any] {
    let data = try Data(contentsOf: Self.root.appending(path: "\(target)/PrivacyInfo.xcprivacy"))
    return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
  }

  /// `unlinked`: the types besides the counts that carry nothing tying them to anyone (the
  /// error reports, ErrorReports.swift: no member id, name or code).
  private func collected(_ m: [String: Any], unlinked: Set<String> = []) throws -> Set<String> {
    let types = try #require(m["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
    for t in types {
      // never tracking; linked to the user, but the anonymous counts, for Analytics alone,
      // and the error reports
      let type = t["NSPrivacyCollectedDataType"] as? String
      let counts = type == "NSPrivacyCollectedDataTypeProductInteraction"
      let short = type?.replacingOccurrences(of: "NSPrivacyCollectedDataType", with: "") ?? "?"
      #expect(t["NSPrivacyCollectedDataTypeLinked"] as? Bool == !(counts || unlinked.contains(short)), "\(short)")
      #expect(t["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
      if counts { #expect(t["NSPrivacyCollectedDataTypePurposes"] as? [String] == ["NSPrivacyCollectedDataTypePurposeAnalytics"]) }
    }
    return Set(types.compactMap { ($0["NSPrivacyCollectedDataType"] as? String)?.replacingOccurrences(of: "NSPrivacyCollectedDataType", with: "") })
  }

  private func reasons(_ m: [String: Any]) throws -> [String: [String]] {
    let apis = try #require(m["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
    var out: [String: [String]] = [:]
    for a in apis {
      let type = try #require(a["NSPrivacyAccessedAPIType"] as? String)
      out[type.replacingOccurrences(of: "NSPrivacyAccessedAPICategory", with: "")] = a["NSPrivacyAccessedAPITypeReasons"] as? [String]
    }
    return out
  }

  /// Every Swift file of an app's folder and the kit's sources it links.
  private func source(_ folders: [String]) throws -> String {
    var text = ""
    for folder in folders {
      let dir = Self.root.appending(path: folder)
      let files = try #require(FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil))
      for case let url as URL in files where url.pathExtension == "swift" {
        text += try String(contentsOf: url, encoding: .utf8) + "\n"
      }
    }
    return text
  }

  private static let kit = ["ThrowingWoodKit/Sources/KubbRenderer", "ThrowingWoodKit/Sources/KubbPitch", "ThrowingWoodKit/Sources/KubbEngine"]

  @Test(arguments: ["ThrowingWood", "ThrowingWoodTV", "ThrowingWoodVision"]) func eachAppDeclaresTheAPIsItUses(_ app: String) throws {
    let m = try manifest(app)
    #expect(m["NSPrivacyTracking"] as? Bool == false)
    #expect((m["NSPrivacyTrackingDomains"] as? [String])?.isEmpty == true)
    #expect(try reasons(m) == ["UserDefaults": ["CA92.1"], "SystemBootTime": ["35F9.1"]])
    // the app and the kit it links use both (the iPhone's clock is the kit's PitchAudio):
    // the declarations are not stale
    let all = try source([app] + Self.kit)
    #expect(all.contains("UserDefaults"), "\(app)")
    #expect(all.contains("systemUptime"), "\(app)")
    // and neither uses a category it does not declare: file timestamps, disk space or the
    // active keyboards
    for api in [
      "creationDate", "modificationDate", "contentModificationDate", "attributesOfItem", "getattrlist",
      "volumeAvailableCapacity", "volumeTotalCapacity", "attributesOfFileSystem", "systemFreeSize", "statfs",
      "activeInputModes", "mach_absolute_time",
    ] {
      #expect(!all.contains(api), "\(app) uses \(api): declare its category and reason in PrivacyInfo.xcprivacy")
    }
  }

  /// The iPhone: the worksheet's ten types; no Contact Info Name (a name is generated from
  /// the game's words or, from 3.0, typed as a player's or pitch's name in the game, not a
  /// person's contact name). From 3.0 typed names are Other User Content, linked. Crash Data (2.1): MetricKit's crash,
  /// told on the next launch as an error report, not linked. Its error reports fall under
  /// Other Diagnostic Data, declared linked for feedback. From 2.1 an optional account:
  /// its Email Address (and the newsletter's box) and the card's city, Coarse Location.
  @Test func theIPhoneCollectsTheWorksheetsTenTypes() throws {
    #expect(
      try collected(manifest("ThrowingWood"), unlinked: ["CrashData"])
        == [
          "UserID", "DeviceID", "GameplayContent", "CustomerSupport", "OtherDiagnosticData", "CrashData",
          "ProductInteraction", "EmailAddress", "CoarseLocation", "OtherUserContent",
        ])
  }

  /// The Apple TV joins pitches as the iPhone does, but has no feedback or share, and
  /// no device-wide id: User ID and Gameplay Content, and the counts; from 2.1 its error
  /// reports, Other Diagnostic Data not linked.
  @Test func theTVCollectsWhatItsPitchesSend() throws {
    #expect(
      try collected(manifest("ThrowingWoodTV"), unlinked: ["OtherDiagnosticData"])
        == ["UserID", "GameplayContent", "OtherDiagnosticData", "ProductInteraction"])
    // its source never names the device-wide store; the one it gets by default is never
    // written (below)
    #expect(!(try source(["ThrowingWoodTV"])).contains("DeviceMemberIDStore"))
  }

  /// Vision Pro has no online play: it sends the anonymous counts and, from 2.1, its error
  /// reports (Other Diagnostic Data, not linked), and from 3.2 its crashes from MetricKit
  /// as the iPhone does (Crash Data, not linked). It reads /versions.json (`UpdateCheck`),
  /// a plain GET that carries nothing of the player's.
  @Test func visionProCollectsOnlyTheCountsAndErrors() throws {
    #expect(
      try collected(manifest("ThrowingWoodVision"), unlinked: ["OtherDiagnosticData", "CrashData"])
        == ["ProductInteraction", "OtherDiagnosticData", "CrashData"])
    let own = try source(["ThrowingWoodVision"])
    for net in ["URLSession", "PitchAPI", "OnlinePitch", "PitchClient", "SoloShare"] {
      #expect(!own.contains(net), "Vision Pro uses \(net): its manifest must declare what it collects")
    }
  }

  /// Why the TV declares no Device ID: it joins as a player only the fresh 12 character
  /// codes it makes, which get a member id of their own, and watches under an observer id
  /// kept in memory; neither reads or writes the device-wide id (`kubb.member`).
  @Test func theTVsJoinsNeverKeepADeviceWideID() throws {
    @MainActor final class Spy: MemberIDStore {
      var saved: [String] = []
      var loads = 0
      func load() -> String? { loads += 1; return "device-wide-id-1" }
      func save(_ id: String) { saved.append(id) }
    }
    let url = try #require(URL(string: "ws://127.0.0.1:9"))
    let spy = Spy()
    let fresh = PitchLink.fresh().code
    let made = try PitchClient(url: url, pitch: fresh, appVersion: "test", store: spy, create: true)
    #expect(made.you != "device-wide-id-1")
    #expect(spy.saved.isEmpty && spy.loads == 0)
    // watching any code, a short old one too: the observer's own id, not the device's
    let watching = try PitchClient(
      url: url, pitch: "abcdefgh", appVersion: "test",
      store: spy.joining(observing: true, observer: ObserverMemberIDStore()), observing: true)
    #expect(watching.you != "device-wide-id-1")
    #expect(spy.saved.isEmpty)
  }
}
