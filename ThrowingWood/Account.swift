import AuthenticationServices
import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// Accounts on the iPhone and iPad (Throwing Wood 2.1; the web's src/ui/account.js, its
// words and its order). Everything here shows only while /versions.json's
// `social.accounts` is exactly true (`AccountStore.isOn`). The sign-in state is on home
// itself, in the masthead (Jamie, 2026-12-09: "I want sign in status to be visible on the
// main screen not hidden in options"): SIGN IN when signed out, the card's king and name
// when signed in. The account card, sign-in and the player card are cards over whatever is
// under them (`AccountSheet`), so the badge moment and a pitch can open sign-in too.
//
// Nothing typed here reaches another player: the card's name is generated, its king is
// picked, and its city is picked from the api's search. The email is never shown to
// anyone else. No Turnstile token yet (Jamie, 2026-12-09: "No token now, Turnstile
// later"): the api's observe mode refuses nothing; a check comes before enforce.

/// The words, in one place (the web's ACCOUNT_TEXT).
enum AccountText {
  static var section: String { gameText("Account") }
  static var signedOut: String { gameText("Sign in to use your own name, earn badges, keep your pitches and play as you on any device.") }
  static var signIn: String { gameText("SIGN IN") }
  static var sheetTitle: String { gameText("Sign in") }
  static var sheetLead: String { gameText("We send a six-digit code to your email. No player ever sees your email.") }
  static var email: String { gameText("Email") }
  static var newsletter: String { gameText("Send me the newsletter") }
  static var send: String { gameText("SEND CODE") }
  static var notNow: String { gameText("NOT NOW") }
  static var back: String { gameText("BACK") }
  static var codeTitle: String { gameText("Check your email") }
  static func codeLead(_ email: String) -> String {
    // the web's also offers the mail's link; that signs in a browser, not this app
    gameText("We sent a code to \(email). Type it here.")
  }
  static var code: String { gameText("Six-digit code") }
  static var verify: String { gameText("SIGN IN") }
  static var codeWorks: String { gameText("The code works for 15 minutes.") }
  static var newCode: String { gameText("Send a new one") }
  static var newCodeNow: String { gameText("Send a new code") }
  static var codeWrong: String { gameText("That code didn't work. Check the newest email.") }
  static func signedInAs(_ email: String) -> String { gameText("Signed in as \(email). No other player sees it.") }
  static var editCard: String { gameText("EDIT PROFILE") }
  static var makeCard: String { gameText("MAKE YOUR PROFILE") }
  static var noCard: String { gameText("No profile yet. Make one so players see your name and king.") }
  static var newsletterRow: String { gameText("Newsletter") }
  static var signOut: String { gameText("SIGN OUT") }
  static var signOutEverywhere: String { gameText("SIGN OUT EVERYWHERE") }
  static var download: String { gameText("DOWNLOAD MY DATA") }
  static var remove: String { gameText("DELETE ACCOUNT") }
  static var removeTitle: String { gameText("Delete your account?") }
  static var removeGoes: String { gameText("Your name, profile, badges and pitches go for good.") }
  static func removeStays(_ tag: String) -> String {
    gameText("Games you played stay in the other players' logs under your tag, \(tag).")
  }
  static var removeFinal: String { gameText("This can't be undone.") }
  static var cancel: String { gameText("CANCEL") }
  // SIGN OUT EVERYWHERE asks first, as DELETE ACCOUNT does (the web's #409)
  static var everywhereTitle: String { gameText("Sign out everywhere?") }
  static var everywhereLead: String {
    gameText("Every phone and browser signed in as you signs out. Your games and badges stay.")
  }
  static func everywhereFailed(_ why: String) -> String {
    gameText("Signed out here. Your other devices may still be signed in: sign in again and try SIGN OUT EVERYWHERE. \(why)")
  }
  static var cardTitle: String { gameText("Your profile") }
  static var cardLead: String { gameText("This is what other players see.") }
  static var name: String { gameText("Your name") }
  static var nameNote: String { gameText("Your real name or a nickname. We check every name is kind.") }
  static var unkind: String { gameText("Pick another name. That one isn't kind.") }
  static var king: String { gameText("Your king") }
  static var kingNeeded: String { gameText("Pick a king to save.") }
  static func kingNote(_ name: String?, _ n: Int) -> String {
    guard let name else { return gameText("\(n) to pick from, swipe for more.") }
    return gameText("\(name). \(n) to pick from, swipe for more.")
  }
  static var city: String { gameText("City") }
  static var cityPrompt: String { gameText("Search for your city") }
  static var cityNone: String { gameText("No city by that name. Try another spelling.") }
  /// The city is optional (2.1.2, the You board; the web's #353): REMOVE takes it off.
  static var cityOptional: String { gameText("(you can skip it)") }
  static var cityRemove: String { gameText("REMOVE") }
  static var save: String { gameText("SAVE") }
  static var later: String { gameText("LATER") }
  static var done: String { gameText("DONE") }
  static var checking: String { gameText("Checking...") }
}

/// The account cards, one at a time, over whatever is on the screen.
enum AccountSheet: Equatable {
  case signIn
  case methods(String)
  /// The player card editor; `first` right after a first sign-in (LATER, not BACK).
  case card(first: Bool)
  case confirmDelete
  /// SIGN OUT EVERYWHERE's question (the web's #409): CANCEL leaves it.
  case confirmSignOutAll
}

extension GameModel {
  static var appleEnabled: Bool {
    Bundle.main.object(forInfoDictionaryKey: "TWAppleSignIn") as? String == "YES"
  }

  var appleSignIn: Bool { Self.appleEnabled && socialOn(.appleSignIn) }
  var appleLink: Bool { Self.appleEnabled && socialOn(.appleLink) }

  func completeSignIn(_ player: Account, made: Bool) {
    if made { AppCounter.shared.count(.action(.accountCreated)) }
    account.signedIn(player)
    if player.card == nil { accountSheet = .card(first: true) }
    else { closeAccountSheet() }
  }

  /// A social part's switch (/versions.json `social`): on only when the file says exactly
  /// true. A Debug build may force parts on with `SOCIAL=accounts,pitches` in its scheme
  /// (the web's `?social=` on 127.0.0.1).
  func socialOn(_ part: SocialPart) -> Bool {
    guard !Self.offlineCandidate else { return false }
    #if DEBUG
      if let forced = ProcessInfo.processInfo.environment["SOCIAL"],
        forced.split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) == part.rawValue })
      {
        return true
      }
    #endif
    return settings?.socialOn(part) == true
  }

  /// The account from home's masthead: signed in, the profile (Settings, which holds it:
  /// Jamie, 2026-12-10); signed out, SIGN IN is the one thing to do, straight to it.
  func openAccount() {
    guard account.isOn else { return }
    if account.signedIn || !account.checked {
      backToProfile()
    } else {
      accountSheet = .signIn
    }
  }

  /// Back from an account card (the editor, a question) to where it was asked: the card
  /// closes over Settings (its account rows, 3.1) or your profile, which is opened when
  /// neither is the screen.
  func backToProfile() {
    closeAccountSheet()
    guard account.signedIn else { return }
    if settingsOver && homePath.isEmpty { return }
    if homePath.last != .profile, homePath.last != .settings { push(.profile) }
  }

  /// Sign-in from anywhere (the badge moment's "Sign in to keep these"): shows the sign-in
  /// card and answers once the account cards close, true when signed in.
  func signIn() async -> Bool {
    guard account.isOn else { return false }
    if account.signedIn { return true }
    accountSheet = .signIn
    return await withCheckedContinuation { signInWaiters.append($0) }
  }

  /// The account cards close; anyone waiting on a sign-in is told how it went.
  func closeAccountSheet() {
    accountSheet = nil
    account.forgetEnded()
    if account.signedIn { accountSaid = nil }
    let waiting = signInWaiters
    signInWaiters.removeAll()
    for w in waiting { w.resume(returning: account.signedIn) }
  }

  /// Asks the api who this device is: at launch and on return (quiet on every failure).
  func refreshAccount() {
    account.isOn = socialOn(.accounts)
    guard account.isOn else { return }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      // the review pictures' signed-in player (REVIEW_ACCOUNT=<an invented name>), Snow king
      // of an invented city: no api asked
      if let name = ProcessInfo.processInfo.environment["REVIEW_ACCOUNT"], !name.isEmpty {
        let city = AccountCity.read(try? JSONNode.parse(#"{"name":"Duluth","region":"Minnesota","country":"US"}"#))
        // REVIEW_EMAIL: their address, as long as Apple's hidden ones; REVIEW_CARD=none: made
        // a moment ago, with no profile yet
        let env = ProcessInfo.processInfo.environment
        var player = Account(
          id: "review", email: env["REVIEW_EMAIL"] ?? "player@example.com", newsletter: false,
          card: env["REVIEW_CARD"] == "none" ? nil : AccountCard(name: name, king: "snow", city: city), tag: "#K7QM3RXT",
          emotes: EmoteReview.mine() == nil
            ? [] : [EmoteCount(id: "on-fire", count: 12), EmoteCount(id: "ready", count: 7), EmoteCount(id: "crown-tip", count: 3)])
        if env["REVIEW_MODE_BADGES"] == "1" { player.turnNotices = true }
        // REVIEW_LINKED=apple,steam: the sign-in methods linked to it
        player.linked = (ProcessInfo.processInfo.environment["REVIEW_LINKED"] ?? "").split(separator: ",").map(String.init)
        account.review(player)
        return
      }
    #endif
    Task { await account.refresh() }
  }

  /// The card's name is the device's name (the web's `device.setName`), so a 2.0 member
  /// on a pitch sees the same name the card carries.
  func followCard(_ card: AccountCard?) {
    guard let card, let names = offline?.names, names.valid(.player, card.name).ok, card.name != name else { return }
    name = card.name
  }
}

// MARK: - Home

struct AvatarPicture: View {
  let king: String?
  var size: CGFloat = 44
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = Art.avatar(king, points: size, scale: scale) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        Circle().fill(Color.woodField)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

// MARK: - The layer

/// The account card shown, over everything (GameView's top layer).
struct AccountLayer: View {
  let model: GameModel
  let sheet: AccountSheet
  var body: some View {
    switch sheet {
    case .signIn: SignInCardView(model: model)
    case .methods(let id): SignInMethodsCard(model: model, id: id).id(id)
    case .card(let first): PlayerCardEditor(model: model, first: first)
    case .confirmDelete: DeleteAccountCard(model: model)
    case .confirmSignOutAll: SignOutAllCard(model: model)
    }
  }
}

/// A status line under a card's rows, read out when it changes.
struct AccountStatus: View {
  let text: String
  var bold = false
  var body: some View {
    if !text.isEmpty {
      Text(text).font(bodyFont(15, bold ? .bold : .regular, relativeTo: .callout)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.updatesFrequently)
        .onAppear { AccessibilityNotification.Announcement(text).post() }
        .onChange(of: text) { _, said in AccessibilityNotification.Announcement(said).post() }
    }
  }
}

/// A box to tick: a 3 pt ink square, the tick ink, the words beside it, 48 pt tall.
struct CheckRow: View {
  let label: String
  @Binding var on: Bool
  var id = ""
  var body: some View {
    Button {
      on.toggle()
    } label: {
      HStack(spacing: 12) {
        ZStack {
          RoundedRectangle(cornerRadius: 4).fill(on ? Color.woodInk : Color.woodPaper)
          RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.line)
          if on {
            Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.woodPaper)
          }
        }
        .frame(width: 26, height: 26)
        Text(label).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .frame(minHeight: TW.touch)
      .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(on ? gameText("Ticked") : gameText("Not ticked"))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier(id)
  }
}

// MARK: - The account card


struct ExportedData: Identifiable {
  let url: URL
  var id: URL { url }
}

/// The system's share sheet, for DOWNLOAD MY DATA's file.
struct ShareSheet: UIViewControllerRepresentable {
  let items: [Any]
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: items, applicationActivities: nil)
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// DELETE ACCOUNT's question (the web's `confirmDelete`): what goes, what stays, CANCEL
/// quiet and DELETE ACCOUNT plain, never marigold.
struct DeleteAccountCard: View {
  let model: GameModel
  @State private var said = ""
  @State private var busy = false
  private var lines: [String] {
    [AccountText.removeGoes, model.account.account?.tag.map(AccountText.removeStays), AccountText.removeFinal].compactMap { $0 }
  }
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.removeTitle).cardTitle(28)
        ForEach(lines, id: \.self) { line in
          Text(line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        }
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        QuietButton(AccountText.cancel) { model.backToProfile() }
      } trailing: {
        Button(AccountText.remove) { remove() }.buttonStyle(WoodButton())
          .accessibilityIdentifier("account-delete-confirm")
      }
    }
    .disabled(busy)
  }
  private func remove() {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.remove()
        model.accountSaid = gameText("Your account is deleted.")
        model.backToProfile()
      } catch {
        said = AccountWords.of(error)
      }
    }
  }
}

/// SIGN OUT EVERYWHERE's question (the web's confirmSignOutAll, #409): CANCEL quiet,
/// SIGN OUT EVERYWHERE plain.
struct SignOutAllCard: View {
  let model: GameModel
  @State private var said = ""
  @State private var busy = false
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.everywhereTitle).cardTitle(28)
        Text(AccountText.everywhereLead).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        QuietButton(AccountText.cancel) { model.backToProfile() }
          .accessibilityIdentifier("signout-all-no")
      } trailing: {
        Button(AccountText.signOutEverywhere) { signOutAll() }.buttonStyle(WoodButton())
          .accessibilityIdentifier("signout-all-yes")
      }
    }
    .disabled(busy)
  }
  private func signOutAll() {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.signOut(everywhere: true)
      } catch {
        // this device is signed out whatever the api said, so the question has nothing
        // left to do; the other devices may not be: say so on Settings (Codex on #252)
        model.accountSaid = AccountText.everywhereFailed(AccountWords.of(error))
      }
      model.backToProfile()
    }
  }
}

// MARK: - Signing in

/// The code (the web's `.account-code-boxes`): six boxes over one real field, which takes a
/// paste and the code the phone offers, the next box ringed in marigold.
struct SignInCodeBoxes: View {
  @Binding var code: String
  let ringed: Bool
  var body: some View {
    let typed = Array(code.filter(\.isNumber).prefix(6))
    HStack(spacing: 8) {
      ForEach(0..<6, id: \.self) { i in
        Text(i < typed.count ? String(typed[i]) : " ")
          .font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
          .frame(maxWidth: .infinity).frame(height: 56)
          .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .modifier(PickedRing(on: ringed && i == min(typed.count, 5), radius: TW.controlRadius, offset: 1))
      }
    }
    .accessibilityHidden(true)
    .overlay {
      TextField(AccountText.code, text: $code, prompt: Text(verbatim: ""))
        .textFieldStyle(.plain)
        .keyboardType(.numberPad).textContentType(.oneTimeCode)
        .foregroundStyle(.clear).tint(.clear)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityIdentifier("signin-code")
    }
  }
}

/// An address no player uses asks before it makes one (CREATE PLAYER), always, as the web
/// does: a mistyped address made a second, empty player.
/// Email (SEND CODE stays off until the address looks right), the newsletter (unticked), then
/// the six-digit code.
struct SignInCardView: View {
  let model: GameModel
  @State private var email = ""
  @State private var newsletter = false
  @State private var code = ""
  /// A wrong code and an old one get the same line, the boxes empty, and a new code is offered.
  @State private var refused = false
  @State private var stage = Stage.email
  @State private var said = ""
  @State private var busy = false
  @State private var usingApple = false
  @State private var choice: EmailChoice?
  @FocusState private var focus: Field?
  enum Stage { case email, code, create }
  enum Field { case email, code }

  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        switch stage {
        case .email:
          Text(AccountText.sheetTitle).cardTitle()
          if model.appleSignIn {
            AppleAccess(model: model, player: nil, active: $usingApple) { focus = .email }
              .disabled(busy)
          }
          if !usingApple {
            Text(AccountText.sheetLead).helperText()
            Text(AccountText.email).labelStyle().accessibilityHidden(true)
            TextField(AccountText.email, text: $email, prompt: Text(verbatim: "")).cardField()
              .keyboardType(.emailAddress).textContentType(.emailAddress)
              .textInputAutocapitalization(.never).autocorrectionDisabled()
              .submitLabel(.send).onSubmit(send)
              .focused($focus, equals: .email)
              .accessibilityIdentifier("signin-email")
            CheckRow(label: AccountText.newsletter, on: $newsletter, id: "signin-newsletter")
          }
        case .create:
          Text(gameText("Create a player?")).cardTitle()
          Text(gameText("No player uses \(email).")).font(bodyFont(15, relativeTo: .body)).foregroundStyle(Color.woodInk)
            .fixedSize(horizontal: false, vertical: true)
          Text(gameText("Already play? Go back and try the email you used before.")).helperText()
        case .code:
          Text(AccountText.codeTitle).cardTitle()
          Text(AccountText.codeLead(email.trimmingCharacters(in: .whitespaces))).helperText()
          SignInCodeBoxes(code: $code, ringed: focus == .code)
            .focused($focus, equals: .code)
            .onChange(of: code) { _, typed in
              if typed.count > 6 { code = String(typed.prefix(6)) }
              if refused, !typed.isEmpty { said = "" }
              // the digits as handed over: read back from the state, a fast burst can be behind
              verify(typed)
            }
          if refused { AccountStatus(text: said, bold: true) }
          HStack(alignment: .firstTextBaseline, spacing: 5) {
            if !refused { Text(AccountText.codeWorks).helperText() }
            Button {
              stage = .email
              code = ""
              said = ""
            } label: {
              Text(refused ? AccountText.newCodeNow : AccountText.newCode).font(bodyFont(15, .bold, relativeTo: .footnote)).underline()
                .foregroundStyle(Color.woodInk).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 14).contentShape(Rectangle()).padding(.vertical, -14)
            }.buttonStyle(.gamePlain)
          }
        }
        if stage != .code || !refused { AccountStatus(text: said) }
      }
    } buttons: {
      ButtonRow {
        QuietButton(stage == .email ? AccountText.notNow : AccountText.back) {
          if stage != .email {
            stage = .email
            choice = nil
            said = ""
          } else {
            // back to whatever was under it: home, Settings or the badge moment
            model.closeAccountSheet()
          }
        }
      } trailing: {
        switch stage {
        case .email:
          if !usingApple {
            Button(action: send) { Text(AccountText.send).frame(minWidth: 96) }
              .buttonStyle(WoodButton(accent: AccountInput.canSend(email: email)))
              .disabled(busy || !AccountInput.canSend(email: email))
              .accessibilityIdentifier("signin-send")
          }
        case .create:
          Button(gameText("CREATE PLAYER"), action: create).buttonStyle(WoodButton(accent: true))
            .disabled(busy || choice == nil).accessibilityIdentifier("player-create")
        case .code:
          Button { verify(code) } label: { Text(AccountText.verify).frame(minWidth: 96) }
            .buttonStyle(WoodButton(accent: true))
            .disabled(busy || !AccountInput.validCode(code))
            .accessibilityIdentifier("signin-verify")
        }
      }
    }
    .onAppear { if !model.appleSignIn { focus = .email } }
  }

  private func send() {
    guard !busy, !usingApple, AccountInput.canSend(email: email) else { return }
    busy = true
    said = gameText("Sending...")
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.api.start(email: email, newsletter: newsletter, existing: true,
          language: ScreenWords.shared.language)
        said = ""
        code = ""
        refused = false
        stage = .code
        focus = .code
      } catch {
        said = AccountWords.of(error)
      }
    }
  }

  private func verify(_ code: String) {
    guard !busy, AccountInput.validCode(code) else { return }
    busy = true
    said = gameText("Signing in...")
    Task { @MainActor in
      defer { busy = false }
      do {
        let (account, made) = try await model.account.api.verified(email: email, code: code, existing: true)
        model.completeSignIn(account, made: made)
      } catch let proof as EmailChoice {
        choice = proof
        stage = .create
        focus = nil
        said = ""
      } catch {
        if ["bad-code", "expired"].contains((error as? PitchError)?.code) {
          said = AccountText.codeWrong
          self.code = ""
          refused = true
          focus = .code
        } else {
          said = AccountWords.of(error)
        }
      }
    }
  }

  private func create() {
    guard let choice, !busy else { return }
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        let player = try await model.account.api.create(email: email, choice: choice)
        model.completeSignIn(player, made: true)
      } catch {
        self.choice = nil
        said = AccountWords.of(error)
      }
    }
  }
}

// MARK: - The player card

/// The card (the web's src/ui/account.js openCardEditor): the name typed (the picker of
/// generated names while `social.typedNames` is off), the 28 avatars in one row to swipe,
/// a city picked from the api's search, if the player likes (REMOVE takes it off). SAVE is
/// on once an avatar is picked.
struct PlayerCardEditor: View {
  let model: GameModel
  let first: Bool
  /// The name: the field, or the picker as Settings has it.
  @State private var row: NamePickerModel?
  @State private var typed: TypedNameModel?
  @State private var king: String?
  @State private var city: AccountCity?
  @State private var search = ""
  @State private var found: [AccountCity] = []
  @State private var searching: Task<Void, Never>?
  @State private var none = false
  @State private var said = ""
  @State private var busy = false
  @FocusState private var cityFocused: Bool

  var body: some View {
    CardScreen(width: 440) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.cardTitle).cardTitle()
        Text(AccountText.cardLead).helperText()
        Text(AccountText.name).labelStyle().accessibilityHidden(true)
        if let typed {
          TypedNameField(model: typed, label: AccountText.name, id: "card-name-typed", focusFirst: false)
        } else if let row {
          NamePickerView(picker: row, size: 26)
        }
        Text(AccountText.king).labelStyle().padding(.top, 6).accessibilityHidden(true)
        kings
        Text(AccountText.kingNote(Art.avatarName(king), Art.avatarChoices.count)).helperText()
          .accessibilityIdentifier("card-king-said")
        cityRow.padding(.top, 6)
        // why SAVE is off, once there is a name to save
        if king == nil, name != nil { Text(AccountText.kingNeeded).helperText().accessibilityIdentifier("card-king-needed") }
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        QuietButton(first ? AccountText.later : AccountText.back) {
          if first { model.closeAccountSheet() } else { model.backToProfile() }
        }
      } trailing: {
        Button(action: save) { Text(AccountText.save) }
          // the go button once there is a name too; plain, it says what the name wants
          .buttonStyle(WoodButton(accent: king != nil && name != nil))
          .disabled(busy || king == nil || (typed == nil && row == nil))
          .accessibilityIdentifier("card-save")
      }
    }
    .onAppear(perform: start)
  }

  private func start() {
    guard row == nil, typed == nil, let names = model.offline?.names else { return }
    let card = model.account.account?.card
    if model.socialOn(.typedNames) {
      typed = TypedNameModel(
        names: names, kind: .player, text: card?.name ?? "", hint: AccountText.nameNote,
        why: ["words": AccountText.unkind, "judged": AccountText.unkind, "never": AccountText.unkind])
    } else {
      let own = card.flatMap { names.passes(.player, $0.name) ? $0.name : nil } ?? model.name
      row = NamePickerModel(names: names, kind: .player, text: own, label: AccountText.name)
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      // the review pictures (TYPED_REVIEW typed or refused; invented names, no api asked)
      if let mode = ProcessInfo.processInfo.environment["TYPED_REVIEW"], let typed {
        typed.text = mode == "refused" ? "Grumpy Gus" : "Sunny Sam"
        if mode == "refused" {
          _ = typed.refused(NameRefusal(why: "judged", suggestions: ["Sunny Gus", "Happy Gus", "Gus the Great"]))
        }
      }
    #endif
    king = card.map { Art.avatarId($0.king) }
    city = card?.city
  }

  /// Any of the 28 avatars (Jamie, 2026-12-09) in one row to swipe, pictures alone, the
  /// picked one in a gold ring and in sight as the card opens (the web's `.you-kings`).
  private var kings: some View {
    let all = Array(Art.avatarChoices.enumerated())
    return ScrollViewReader { row in
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(all, id: \.element.id) { i, choice in
            let on = king == choice.id
            Button { king = choice.id } label: {
              AvatarPicture(king: choice.id, size: 52).clipShape(Circle())
                .frame(width: 56, height: 56)
                .overlay { if on { Circle().strokeBorder(Color.woodGold, lineWidth: 3).padding(-2) } }
                .contentShape(Circle())
            }
            .buttonStyle(.gamePlain)
            .accessibilityLabel(choice.name)
            .accessibilityValue(SegmentWords.value(index: i, count: all.count, selected: on))
            .accessibilityIdentifier("card-king-\(choice.id)")
            .id(choice.id)
          }
        }
        .padding(3)
      }
      .scrollIndicators(.hidden)
      .onAppear { if let king { row.scrollTo(king, anchor: .center) } }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(AccountText.king)
    .accessibilityIdentifier("card-kings")
  }

  /// City, and its field under it.
  private var cityRow: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text(AccountText.city).labelStyle()
        Text(AccountText.cityOptional).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
      }
      .accessibilityElement(children: .combine)
      cityPicker
    }
  }

  @ViewBuilder private var cityPicker: some View {
    if let city {
      HStack(spacing: 10) {
        Text(city.text).font(bodyFont(16, .bold, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 4)
        Button(AccountText.cityRemove) {
          self.city = nil
          search = ""
          found = []
        }
        .buttonStyle(WoodButton(side: 10))
      }
      .accessibilityElement(children: .contain)
    } else {
      ScrollViewReader { proxy in
        citySearch
          // the places show under the field, which sits at the card's foot: scroll them
          // into sight above SAVE and the keyboard (QA 2026-12-10: they were hidden)
          .onChange(of: found.map(\.text)) { _, places in
            guard !places.isEmpty else { return }
            withAnimation { proxy.scrollTo("city-results", anchor: .bottom) }
          }
          .onChange(of: none) { _, none in
            guard none else { return }
            withAnimation { proxy.scrollTo("city-results", anchor: .bottom) }
          }
          // the whole field over the keyboard, once that has taken its room
          .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            guard cityFocused else { return }
            withAnimation { proxy.scrollTo("city-results", anchor: .bottom) }
          }
      }
    }
  }

  @ViewBuilder private var citySearch: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField(AccountText.cityPrompt, text: $search, prompt: fieldPrompt(AccountText.cityPrompt))
        .font(bodyFont(17, relativeTo: .body))
        .textContentType(.addressCity).autocorrectionDisabled()
        .padding(.horizontal, 12).frame(minHeight: TW.touch)
        .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .focused($cityFocused)
        .accessibilityIdentifier("card-city")
        .onChange(of: search) { _, text in look(text) }
      if none { Text(AccountText.cityNone).helperText() }
      ForEach(found) { place in
        Button {
          city = place
          found = []
        } label: {
          Text(place.text).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
            .frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading)
            .padding(.horizontal, 10)
            .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
      }
      Color.clear.frame(height: 1).id("city-results")
    }
  }

  /// The name to save, nil while there is none (as the web's SAVE).
  private var name: String? { typed == nil ? row?.text : typed?.clean }

  /// The search, asked a moment after typing stops.
  private func look(_ text: String) {
    searching?.cancel()
    none = false
    guard text.trimmingCharacters(in: .whitespaces).count >= 2 else {
      found = []
      return
    }
    searching = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled else { return }
      do {
        let places = try await model.account.api.places(text)
        guard !Task.isCancelled else { return }
        found = places
        none = places.isEmpty
        said = ""
      } catch {
        said = AccountWords.of(error)
      }
    }
  }

  private func save() {
    guard !busy, let king else { return }
    if let typed, !typed.check() { return }
    guard let name else { return }
    busy = true
    said = gameText("Saving...")
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.saveCard(name: name, king: king, city: city)
        said = ""
        if first { model.closeAccountSheet() } else { model.backToProfile() }
      } catch let refusal as NameRefusal {
        // a typed name the api refused: said under the field, with its suggestions
        typed?.refused(refusal)
        said = typed == nil ? refusal.words : ""
      } catch {
        said = AccountWords.of(error)
      }
    }
  }
}

extension GameModel {
  /// Revision 3 joins (2.1, while `social.pitches` is on): the signed-in card on every
  /// join, a guest's join without one. Nil keeps every join the 2.0 app's revision 2.
  var pitchCards: PitchCards? {
    guard socialOn(.pitches) else { return nil }
    let cards = account.cards
    let signedIn = account.isOn && account.signedIn
    if signedIn { Task { await cards.ensure() } }
    // signed in, the first join waits a moment for a card asked for its pitch, and hears
    // when another device of the account is the one in use (web 3.2.25)
    var ready: (@MainActor () async -> String?)?
    if signedIn { ready = { @MainActor in await cards.ensure() } }
    return PitchCards(
      current: { cards.current() }, renew: { await cards.renew() }, ready: ready,
      elsewhere: { cards.elsewhere })
  }
}

/// Prepared before SwiftUI hands the request to Apple. The attempt is bound
/// to the player and initiating session, including while the OS sheet is up.
struct AppleAccess: View {
  let model: GameModel
  let player: Account?
  @Binding var active: Bool
  let done: () -> Void
  @State private var attempt: AppleAttempt?
  @State private var round = 0
  @State private var stage = Stage.loading
  @State private var message = ""
  @State private var task: Task<Void, Never>?
  enum Stage { case loading, ready, authorizing, checking, choice(Bool), link, failed }

  var body: some View {
    VStack(spacing: 10) {
      switch stage {
      case .loading:
        Text(gameText("Preparing Apple sign-in…")).helperText()
      case .ready, .authorizing:
        if let attempt {
          SignInWithAppleButton(.continue) { request in
            request.state = attempt.state
            request.nonce = attempt.nonce
            request.requestedScopes = [.email]
            active = true
            stage = .authorizing
          } onCompletion: { result in
            guard self.attempt === attempt else { return }
            do {
              guard let credential = try result.get().credential as? ASAuthorizationAppleIDCredential,
                let identity = credential.identityToken, let token = String(data: identity, encoding: .utf8),
                let data = credential.authorizationCode, let code = String(data: data, encoding: .utf8)
              else { throw PitchError("apple-proof") }
              verify(attempt, state: credential.state, token: token, code: code, user: credential.user)
            } catch { fail(error) }
          }
          .signInWithAppleButtonStyle(.black)
          .frame(maxWidth: 320).frame(height: 48)
          .accessibilityIdentifier("apple-start")
        }
      case .checking:
        Text(gameText("Please wait…")).helperText()
      case .choice(let canCreate):
        Text(gameText("Already play? Sign in by email, then link Apple in Settings to keep your games.")).helperText()
        if !canCreate { Text(gameText("Use email to continue.")).helperText() }
        Button(gameText("I have a player")) { reset(); done() }
          .buttonStyle(WoodButton()).accessibilityIdentifier("apple-existing")
        if canCreate && model.socialOn(.appleCreate) {
          Button(gameText("Create a player")) { confirm() }.buttonStyle(WoodButton()).accessibilityIdentifier("apple-create")
        }
      case .link:
        if let player {
          Text(gameText("Link Apple to \(player.card?.name ?? gameText("your player")) \(player.tag ?? "")? Apple will open this player on other devices."))
            .helperText()
          QuietButton(gameText("Cancel")) { reset() }
          Button(gameText("Link Apple")) { confirm() }.buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("apple-link")
        }
      case .failed:
        AccountStatus(text: message)
        QuietButton(gameText("Try Apple again")) { reset() }
      }
    }
    .frame(maxWidth: .infinity)
    .task(id: round) {
      do {
        let next = try await AppleAttempt(api: model.account.api, audience: Bundle.main.bundleIdentifier ?? "", accountID: player?.id)
        if Task.isCancelled { Task { await next.cancel() }; return }
        attempt = next
        stage = .ready
      } catch { if !Task.isCancelled { fail(error) } }
    }
    .onDisappear { discard() }
  }

  private func discard() {
    task?.cancel()
    if let attempt { Task { await attempt.cancel() } }
    attempt = nil
  }

  private func reset() {
    discard()
    active = false
    stage = .loading
    round += 1
  }

  private func fail(_ error: Error) {
    if (error as? ASAuthorizationError)?.code == .canceled { reset(); return }
    discard()
    active = false
    switch (error as? PitchError)?.code {
    case "email-required": message = gameText("Sign in again by email, then return to Settings within ten minutes.")
    case "account-changed", "apple-linked", "email-linked":
      message = gameText("Check your player. Sign in with your existing email to keep your games.")
    case "expired": message = gameText("That Apple request expired. Try again.")
    default: message = gameText("Couldn’t continue with Apple. Try again or use email.")
    }
    stage = .failed
  }

  private func verify(_ current: AppleAttempt, state: String?, token: String, code: String, user: String) {
    stage = .checking
    task = Task { @MainActor in
      do {
        let reply = try await current.verify(state: state, identityToken: token, code: code, user: user)
        guard attempt === current, !Task.isCancelled else { return }
        switch reply {
        case .signedIn(let account): model.completeSignIn(account, made: false)
        case .confirmLink: stage = .link
        case .unlinked(let allowed): stage = .choice(allowed && model.socialOn(.appleCreate))
        }
      } catch { if !Task.isCancelled { fail(error) } }
    }
  }

  private func confirm() {
    guard let attempt else { return }
    stage = .checking
    task = Task { @MainActor in
      do {
        if let player {
          guard model.appleLink else { throw PitchError("unavailable") }
          try await model.account.linkApple(attempt, player: player.id)
          if !Task.isCancelled { done() }
        } else {
          guard model.appleSignIn, model.socialOn(.appleCreate) else { throw PitchError("unavailable") }
          let account = try await attempt.create()
          if !Task.isCancelled { model.completeSignIn(account, made: true) }
        }
      } catch { if !Task.isCancelled { fail(error) } }
    }
  }
}
