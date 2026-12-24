import KubbPitch
import KubbRenderer
import SwiftUI

// Accounts on the Apple TV (Throwing Wood 3.0; Jamie, 2026-12-10: "bring accounts to Apple
// TV which we should do"): a code on the TV confirmed from a phone (the web's /tv/ page,
// backend/api/API.md "Signing in a TV"), so a signed-in TV can host its owner's pitches.
// The TV only: an iPad's pitch display is the iPad app's, which signs in its own way.
// docs/TVOS.md "Signing in".

/// The TV's account: who it is signed in as, the sign-in card's model while it is open,
/// and the owner's pitches. Its session is the Keychain's, like the iPhone's.
@MainActor @Observable final class DisplayAccount {
  private(set) var account: Account?
  private(set) var signIn: TVSignInModel?
  private(set) var pitches: [PitchRecord] = []
  enum PitchesState: Equatable { case looking, shown, failed }
  private(set) var pitchesState = PitchesState.looking
  @ObservationIgnored let api: AccountAPI
  @ObservationIgnored let language: LanguageSettings

  init(appVersion: String) {
    api = AccountAPI(base: PitchEndpoints.api, appVersion: appVersion, session: KeychainAccountSession.shared)
    // the TV's session is apart from the one device in use (API.md "The device in use")
    language = LanguageSettings(api: api)
    api.inUse = false
    if api.holdsSession { expected = KeptAccount.load() }
    language.didSave = { [weak self] saved in
      guard let self, let current = self.account, current.id == saved.id else { return }
      self.account = self.language.preservingLanguage(in: current)
    }
    // the session ended elsewhere (one sign-in at a time: another TV signed in): signed out
    api.onSignedOut = { [weak self] in
      self?.setSession(nil)
      self?.pitches = []
    }
  }

  private func setSession(_ next: Account?) {
    language.replaceSession(next)
    account = next
    expected = nil
    KeptAccount.save(next)
  }

  /// Who the kept session was last for, until the api answers.
  private var expected: Account?
  /// The player on this TV, before the api has answered too (AccountStore.player).
  var player: Account? { account ?? expected }

  var signedIn: Bool { account != nil }

  @ObservationIgnored private let recordings = SoloRecordings.shared
  private var send: WatchCalls.Send {
    { [api] path, method, body in try await api.send(path, method: method, body: body) }
  }

  func submit(owner: String, message: String, paid: @escaping (MatchReceipt) -> Void) {
    guard account?.id == owner else { return }
    let game = recordings.begin(owner: owner, message: message)
    Task {
      guard let result = await recordings.send(game, current: account?.id, using: send),
        account?.id == owner, let receipt = MatchReceipt.read(result) else { return }
      paid(receipt)
    }
  }

  /// Who the kept session is (asks nothing without one).
  func refresh() async {
    guard api.holdsSession else {
      setSession(nil)
      return
    }
    let session = language.session
    let revision = language.revision
    let refreshed = try? await api.me()
    guard language.session == session else { return }
    if let refreshed {
      account = language.refreshed(refreshed, since: revision)
      KeptAccount.save(refreshed)
      await recordings.retry(current: { self.account?.id }, using: send)
    } else if !api.holdsSession { setSession(nil) }
  }

  /// SIGN IN THIS TV: a code, polled until a phone confirms it.
  func beginSignIn() {
    let model = TVSignInModel(api: api)
    signIn = model
    model.begin()
  }
  #if DEBUG || targetEnvironment(simulator)
    func reviewSignIn(_ model: TVSignInModel) { signIn = model }
  #endif
  /// A fresh code once the last one ran out.
  func newCode() { signIn?.begin() }
  /// The card closed; a confirmed sign-in is the account now.
  func endSignIn() {
    if case .signedIn(let a)? = signIn?.stage, account?.id != a.id { setSession(a) }
    signIn?.stop()
    signIn = nil
  }
  /// Seen from the card: signed in while it shows.
  func takeSignIn() {
    if case .signedIn(let a)? = signIn?.stage, account?.id != a.id { setSession(a) }
  }

  /// SIGN OUT: this TV only; the session goes whatever the api says.
  func signOut() async {
    try? await api.signOut()
    guard !api.holdsSession else { return }
    setSession(nil)
    pitches = []
  }

  /// The pitches this account made and that have not faded: Pick a pitch's HOST rows.
  /// `fresh`: the api's answer, never the kept one (HOST on a pitch the kept list lacks).
  func loadPitches(fresh: Bool = false) async {
    pitchesState = .looking
    do {
      pitches = Self.own(
        try await api.accountPitches(wait: fresh) { [weak self] in
          // the kept list was stale: show the api's when it comes, quietly
          Task { @MainActor in
            guard let self, self.account != nil, let again = try? await self.api.accountPitches(),
              self.account != nil else { return }
            self.pitches = Self.own(again)
          }
        })
      pitchesState = .shown
    } catch is CancellationError {
      return
    } catch {
      if !api.holdsSession { setSession(nil) }
      pitchesState = .failed
    }
  }

  /// The pitches this TV may HOST: the owner's lasting, open ones.
  private static func own(_ all: [PitchRecord]) -> [PitchRecord] {
    all.filter { $0.mine && $0.faded == nil && !$0.quick }
  }
}

/// The sign-in card (SETTINGS, SIGN IN THIS TV): the QR code of /tv/#<code>, the address
/// to type and the code in two fours, until a phone confirms it; then who this TV is.
struct TVSignInCard: View {
  let account: DisplayAccount
  let close: () -> Void
  @FocusState private var focused: Bool
  var body: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 22) {
          Text(TVSignInWords.title).font(bigDisplay(64)).foregroundStyle(Color.displayInk)
          content
          HStack(spacing: 24) {
            if again {
              DisplayButton(title: TVSignInWords.newCode, go: true) { account.newCode() }
                .accessibilityIdentifier("tv-signin-new")
            }
            DisplayButton(title: TVSignInWords.close, go: !again, action: close)
              .focused($focused)
              .accessibilityIdentifier("tv-signin-close")
          }
        }
        .frame(width: 1100, alignment: .leading)
      }
    }
    .onAppear { focused = true }
    .onRemoteExit(close)
    .onChange(of: account.signIn?.stage) { _, _ in account.takeSignIn() }
  }

  /// The code ran out, or could not be had: a new one can be asked for.
  private var again: Bool {
    switch account.signIn?.stage {
    case .expired?, .failed?: true
    default: false
    }
  }

  @ViewBuilder private var content: some View {
    switch account.signIn?.stage {
    case .showing(let code)?:
      HStack(alignment: .top, spacing: 40) {
        QRCode(text: PitchEndpoints.tvSignIn(code.code).absoluteString).frame(width: 300, height: 300)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 16) {
          line(TVSignInWords.how)
          Text(PitchEndpoints.shownTvSignIn).font(bigText(32, .bold)).foregroundStyle(Color.displayInk)
          line(TVSignInWords.thenConfirm)
          Text(code.shown).font(bigDisplay(96)).foregroundStyle(Color.displayInk)
            .accessibilityLabel(code.code.map(String.init).joined(separator: " "))
            .accessibilityIdentifier("tv-signin-code")
        }
      }
    case .expired?: line(TVSignInWords.expired)
    case .failed(let said)?: line(said)
    case .signedIn(let a)?: line(TVSignInWords.signedIn(a.card?.name)).accessibilityIdentifier("tv-signin-done")
    case .asking?, nil: line(TVSignInWords.asking)
    }
  }
  private func line(_ text: String) -> some View {
    Text(text).font(bigText(28)).foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
  }
}
