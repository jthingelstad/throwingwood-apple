import KubbPitch
import Observation
import SwiftUI
import UIKit
import UserNotifications

// Watch a pitch's alerts on an iPhone or iPad (Throwing Wood 2.1; KubbPitch Watch.swift,
// the web's backend/api/API.md "Watch a pitch"). Permission is asked after a signed-in
// player's first online match that is not on a house pitch, on FOLLOW in the alerts ask
// (`alertsAskDue`, MatchCards), or on the first tap of FOLLOW on a pitch, never at launch. Once it is given, the device's APNs token goes to the
// signed-in account (`PUT account/device`), again at each launch while signed in (a token
// can change), and is taken off it before signing out (`DELETE account/device`). An alert
// carries its pitch's code: tapping it opens that pitch, as its link does.

@MainActor @Observable final class PushAlerts: NSObject {
  static let shared = PushAlerts()

  /// The app's account (GameModel.account), set when the model is made.
  @ObservationIgnored weak var account: AccountStore?
  /// Opens a pitch by its code (GameModel.join with its link), set when the model is made.
  @ObservationIgnored var open: ((String) -> Void)?
  /// The pitch the screen shows now: its alert is not shown while it is on the screen.
  @ObservationIgnored var showing: (() -> String?)?
  /// A pitch an alert was tapped for before the model could open it.
  @ObservationIgnored private var waiting: String?
  /// Whether the player said no to alerts (or turned them off in Settings).
  private(set) var refused = false
  private(set) var canAsk = false

  /// The token as the api takes it, kept so it can be taken off the account at sign-out.
  private static let tokenKey = "push.token"
  private(set) var token: String? {
    get { UserDefaults.standard.string(forKey: Self.tokenKey) }
    set { UserDefaults.standard.set(newValue, forKey: Self.tokenKey) }
  }
  /// Which account has the token, so it is given once.
  @ObservationIgnored private let registration = DeviceRegistration()

  /// The app launched (AppDelegate): alerts come through here.
  func launched() {
    UNUserNotificationCenter.current().delegate = self
    #if targetEnvironment(simulator)
      // NOTICE_REVIEW=<pitch code>: launched by a tap on that pitch's alert
      if let code = ProcessInfo.processInfo.environment["NOTICE_REVIEW"], !code.isEmpty { tapped(code) }
    #endif
  }

  /// The model is ready: open a pitch an alert was tapped for, and while signed in with
  /// alerts allowed, ask for the token again (it is sent when it comes).
  func ready() {
    if let code = waiting {
      waiting = nil
      open?(code)
    }
    Task { await refresh() }
  }

  /// The first tap of WATCH: asks for permission when it has never been asked. True when
  /// alerts are allowed (the token is asked for then).
  @discardableResult func ask() async -> Bool {
    let center = UNUserNotificationCenter.current()
    var status = await center.notificationSettings().authorizationStatus
    if status == .notDetermined {
      _ = try? await center.requestAuthorization(options: [.alert, .sound])
      status = await center.notificationSettings().authorizationStatus
    }
    let allowed = Self.allows(status)
    canAsk = status == .notDetermined
    refused = status == .denied
    if allowed { UIApplication.shared.registerForRemoteNotifications() }
    return allowed
  }

  /// `ask`, told as the lobby's FOLLOW says it: on, turned off (denied), or neither.
  func askFor() async -> LobbyFollow.Alerts {
    if await ask() { return .on }
    return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied ? .denied : .quiet
  }

  /// Signed in with alerts allowed: ask for the token (sent when it comes).
  func refresh() async {
    guard account?.account != nil else { return }
    let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    canAsk = status == .notDetermined
    refused = status == .denied
    if Self.allows(status) { UIApplication.shared.registerForRemoteNotifications() }
  }

  static func allows(_ status: UNAuthorizationStatus) -> Bool {
    status == .authorized || status == .provisional || status == .ephemeral
  }

  /// APNs gave the device its token: to the signed-in account, unless it has it already.
  func registered(_ data: Data) {
    let hex = PushToken.hex(data)
    token = hex
    guard let store = account, let id = store.account?.id else { return }
    Task {
      await registration.give(
        player: id, token: hex, sandbox: Self.sandbox, calls: WatchCalls(send: store.api.sendCall)
      ) { store.account?.id == id && token == hex }
    }
  }

  /// Before signing out or deleting the account (AccountStore.willSignOut): the token off
  /// the account, so a signed-out device is told nothing more.
  func signingOut() async {
    guard let token, let store = account, store.account != nil else { return }
    await registration.takeOff(token: token, calls: WatchCalls(send: store.api.sendCall))
  }

  /// Signed out by another device: no call is left to make, but the next sign-in here gives
  /// the token again.
  func signedOut() { registration.ended() }

  /// Whether this build's signature uses Apple's development push server (a build Xcode
  /// signed); TestFlight and the App Store use production.
  static let sandbox: Bool = {
    #if targetEnvironment(macCatalyst)
      // a Mac app's profile has another name, and is in Contents, outside its resources
      let url: URL? = Bundle.main.bundleURL.appending(path: "Contents/embedded.provisionprofile")
    #else
      let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
    #endif
    return PushToken.sandbox(profile: url.flatMap { try? Data(contentsOf: $0) })
  }()

  /// An alert was tapped.
  func tapped(_ code: String) {
    AppCounter.shared.count(.action(.pushOpened))
    if let open { open(code) } else { waiting = code }
  }
}

extension PushAlerts: UNUserNotificationCenterDelegate {
  /// An alert while the app is open: shown, unless it is about the pitch on the screen.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    let code = PushToken.pitch(notification.request.content.userInfo)
    return await MainActor.run {
      code != nil && code == showing?() ? [] : [.banner, .list, .sound]
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
      let code = PushToken.pitch(response.notification.request.content.userInfo)
    else { return }
    await MainActor.run { tapped(code) }
  }
}

/// The app's delegate, for what SwiftUI does not pass on: the APNs token.
final class AppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    MainActor.assumeIsolated { PushAlerts.shared.launched() }
    return true
  }
  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
    MainActor.assumeIsolated { PushAlerts.shared.registered(token) }
  }
  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}

extension GameModel {
  /// Alerts open their pitch here, once the model is made (GameView's first appearance).
  func connectAlerts() {
    let alerts = PushAlerts.shared
    guard alerts.account == nil else { return }
    alerts.account = account
    alerts.open = { [weak self] code in self?.join(PitchEndpoints.link(code).absoluteString) }
    alerts.showing = { [weak self] in self?.modeLaunch?.pitchCode ?? self?.online?.link.code }
    account.willSignOut.append { await PushAlerts.shared.signingOut() }
    account.didSignOut.append { PushAlerts.shared.signedOut() }
    // a sign-in asks for the token where the account changes (GameView)
    alerts.ready()
  }
}

/// FOLLOW / FOLLOWING in a pitch lobby's head (the web's src/ui/lobby.jsx `lb-follow`,
/// 2026-12-19): offered by `LobbyFollow.offered`, its state from `GET account/watch`, a
/// tap `PUT` or `DELETE account/watch/<code>`. The first follow asks iOS for alerts (never
/// at launch); a player who says no still follows, and the line under it says so.
struct LobbyFollowToggle: View {
  @Bindable var model: GameModel
  let code: String
  /// Nil until `account/watch` answers (and when it cannot be read): no toggle then.
  @State private var following: Bool?
  @State private var busy = false
  @State private var said: String?

  var body: some View {
    VStack(spacing: 8) {
      if let following {
        Button(action: toggle) {
          Text(following ? LobbyWords.following : LobbyWords.follow)
            .font(displayFont(17, relativeTo: .headline))
            .foregroundStyle(following ? Color.woodPaper : Color.woodInk)
            .padding(.horizontal, 18).frame(minHeight: 44)
            .background(following ? Color.woodInk : Color.woodPaper, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
            .contentShape(Capsule())
        }
        .buttonStyle(.gamePlain).disabled(busy)
        .accessibilityAddTraits(following ? .isSelected : [])
        .accessibilityIdentifier("lobby-follow")
      }
      if let said {
        Text(said).font(bodyFont(14)).foregroundStyle(Color.woodInk)
          .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 12).padding(.vertical, 4)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
          .accessibilityAddTraits(.updatesFrequently)
          .accessibilityIdentifier("lobby-follow-said")
      }
    }
    .task(id: code) { await load() }
  }

  static var device: String {
    #if targetEnvironment(macCatalyst)
      "Mac"
    #else
      UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    #endif
  }

  private func load() async {
    let list = try? await WatchCalls(send: model.account.api.sendCall).watching()
    following = list.map { $0.contains { $0.code == code } }
  }

  private func toggle() {
    guard let was = following, !busy else { return }
    busy = true
    said = nil
    Task {
      defer { busy = false }
      let calls = WatchCalls(send: model.account.api.sendCall)
      do {
        if was { try await calls.unwatch(code) } else { try await calls.watch(code) }
        following = !was
        if was {
          said = LobbyFollow.said(on: false, alerts: nil, device: Self.device)
        } else {
          model.count(.pitchFollowed)
          said = LobbyFollow.said(on: true, alerts: await PushAlerts.shared.askFor(), device: Self.device)
        }
      } catch {
        said = LobbyFollow.refused((error as? PitchError)?.code)
      }
    }
  }
}
