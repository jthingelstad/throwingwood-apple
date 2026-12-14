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
  static let section = "Account"
  static let signedOut = "Optional. An account keeps your profile and your badges. Your email is never shown to other players."
  static let signIn = "SIGN IN"
  static let sheetTitle = "Sign in"
  static let sheetLead = "We will send a six-digit code to your email. No other player ever sees it."
  static let email = "Email"
  static let newsletter = "Send me the Throwing Wood newsletter"
  static let send = "SEND"
  static let back = "BACK"
  static let codeTitle = "Check your mail"
  static func codeLead(_ email: String) -> String {
    "We sent a six-digit code to \(email). It works for 15 minutes. Type it here (the link in the mail signs in a browser, not this app)."
  }
  static let code = "Six-digit code"
  static let verify = "SIGN IN"
  static let newCode = "SEND A NEW CODE"
  static func signedInAs(_ email: String) -> String { "Signed in as \(email). No other player sees it." }
  static let editCard = "EDIT PROFILE"
  static let makeCard = "MAKE YOUR PROFILE"
  static let noCard = "No profile yet."
  static let newsletterRow = "Newsletter"
  static let signOut = "SIGN OUT"
  static let signOutEverywhere = "SIGN OUT EVERYWHERE"
  static let download = "DOWNLOAD MY DATA"
  static let remove = "DELETE ACCOUNT"
  static let removeTitle = "Delete your account?"
  static let removeLead =
    "This removes your email, your profile and everything kept with them, and takes your address off the newsletter. Matches you played stay, with no link to you. It cannot be undone."
  static let keep = "KEEP IT"
  // SIGN OUT EVERYWHERE asks first, as DELETE ACCOUNT does (the web's #409)
  static let everywhereTitle = "Sign out everywhere?"
  static let everywhereLead =
    "This signs you out on every phone and browser, this one too. Your account and profile stay. Sign in again with your email."
  static let stay = "STAY SIGNED IN"
  static func everywhereFailed(_ why: String) -> String {
    "Signed out here. Your other devices may still be signed in: sign in again and try SIGN OUT EVERYWHERE. \(why)"
  }
  static let cardTitle = "Your profile"
  static let cardLead =
    "Everyone on a pitch with you sees your profile. Players who are not regulars on your pitches see only your country."
  static let name = "Name"
  static let king = "Avatar"
  static let city = "City"
  static let cityPrompt = "Search for your city"
  static let cityNone = "No city by that name. Try another spelling."
  /// The city is optional (2.1.2, the You board; the web's #353): REMOVE takes it off.
  static let cityOptional = "Optional."
  static let cityRemove = "REMOVE"
  static let save = "SAVE"
  static let later = "LATER"
  static let done = "DONE"
  static let checking = "Checking..."
}

/// The account cards, one at a time, over whatever is on the screen.
enum AccountSheet: Equatable {
  case signIn
  /// The player card editor; `first` right after a first sign-in (LATER, not BACK).
  case card(first: Bool)
  case confirmDelete
  /// SIGN OUT EVERYWHERE's question (the web's #409): STAY SIGNED IN is the default.
  case confirmSignOutAll
}

extension GameModel {
  /// A social part's switch (/versions.json `social`): on only when the file says exactly
  /// true. A Debug build may force parts on with `SOCIAL=accounts,pitches` in its scheme
  /// (the web's `?social=` on 127.0.0.1).
  func socialOn(_ part: SocialPart) -> Bool {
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

  /// Back from an account card (the editor, a question) to the profile: the card closes
  /// over Settings, which is opened when it is not already the screen.
  func backToProfile() {
    closeAccountSheet()
    guard account.signedIn else { return }
    if homePath.last != .profile { push(.profile) }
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
    if account.signedIn { signOutAllFailed = nil }
    let waiting = signInWaiters
    signInWaiters.removeAll()
    for w in waiting { w.resume(returning: account.signedIn) }
  }

  /// Asks the api who this device is: at launch and on return (quiet on every failure).
  func refreshAccount() {
    account.isOn = socialOn(.accounts)
    guard account.isOn else { return }
    #if targetEnvironment(simulator)
      // the review pictures' signed-in player (REVIEW_ACCOUNT=<an invented name>), Snow king
      // of an invented city: no api asked
      if let name = ProcessInfo.processInfo.environment["REVIEW_ACCOUNT"], !name.isEmpty {
        let city = AccountCity.read(try? JSONNode.parse(#"{"name":"Duluth","region":"Minnesota","country":"US"}"#))
        account.review(
          Account(
            id: "review", email: "player@example.com", newsletter: false,
            card: AccountCard(name: name, king: "snow", city: city), tag: "#K7QM3RXT",
            emotes: EmoteReview.mine() == nil
              ? [] : [EmoteCount(id: "on-fire", count: 12), EmoteCount(id: "ready", count: 7), EmoteCount(id: "crown-tip", count: 3)]))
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

/// A badge's icon at a level (2.1.2, the web's badgeImg), or nothing for a badge the art
/// does not have.
struct BadgeIcon: View {
  let badge: String
  let level: String
  var size: CGFloat = 52
  @Environment(\.displayScale) private var scale
  /// The served icon, for a badge the app has no art for (3.0), with the path it was
  /// fetched from: a new list, level or size asks again (Codex on #239).
  @State private var served: (path: String, image: CGImage)?
  var body: some View {
    let bundled = Art.badge(badge, level: level, points: size, scale: scale)
    let path = bundled == nil ? BadgeDefs.current?.iconPath(badge, level: level, px: Double(size * scale)) : nil
    Group {
      if let image = bundled ?? served.flatMap({ $0.path == path ? $0.image : nil }) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        Color.clear
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
    .task(id: path) {
      guard let path, served?.path != path else { return }
      if let image = await ServedBadgeArt.image(path) { served = (path, image) }
    }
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
    case .card(let first): PlayerCardEditor(model: model, first: first)
    case .confirmDelete: DeleteAccountCard(model: model)
    case .confirmSignOutAll: SignOutAllCard(model: model)
    }
  }
}

/// A status line under a card's rows, read out when it changes.
struct AccountStatus: View {
  let text: String
  var body: some View {
    if !text.isEmpty {
      Text(text).font(bodyFont(15, relativeTo: .callout)).foregroundStyle(Color.woodInk)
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
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(on ? "Ticked" : "Not ticked")
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier(id)
  }
}

// MARK: - The account card


/// The account's rows: the account card's, and Settings' right column in a window at
/// least 1100 by 600 (2.1.2, the Desktop board's profile page): the profile's king, name,
/// king and city line, its badges, your email line, EDIT PROFILE, the newsletter, sign
/// out, download and delete; signed out, SIGN IN.
struct AccountRows: View {
  let model: GameModel
  @Binding var busy: Bool
  @State private var said = ""
  @State private var exported: ExportedData?
  var body: some View {
    let store = model.account
    VStack(alignment: .leading, spacing: 12) {
      if !store.checked && !store.signedIn {
        Text(AccountText.checking).helperText()
      } else if let account = store.account {
        signedIn(account)
      } else {
        if store.endedElsewhere { Text(AccountWords.endedElsewhere).fixedSize(horizontal: false, vertical: true) }
        if let failed = model.signOutAllFailed { Text(failed).fixedSize(horizontal: false, vertical: true) }
        Text(AccountText.signedOut).helperText()
        Button(AccountText.signIn) { model.accountSheet = .signIn }
          .buttonStyle(WoodButton(accent: true))
          .accessibilityIdentifier("account-signin")
      }
      AccountStatus(text: said)
    }
    .sheet(item: $exported) { file in ShareSheet(items: [file.url]) }
  }

  /// The Account section of your profile (the Profile board): who is signed in, the
  /// newsletter, SIGN OUT, SIGN OUT EVERYWHERE, DOWNLOAD MY DATA, DELETE ACCOUNT. The face,
  /// tag, badges and pitches above it are `ProfilePage`'s.
  @ViewBuilder private func signedIn(_ account: Account) -> some View {
    Text(AccountText.signedInAs(account.email)).helperText().accessibilityIdentifier("account-email")
    Rule().padding(.vertical, 2)
    FormRow(AccountText.newsletterRow) { stacked in
      Segmented(
        onOff: AccountText.newsletterRow,
        value: Binding(
          get: { model.account.account?.newsletter == true },
          set: { on in run { try await model.account.setNewsletter(on) } }),
        full: stacked)
    }
    Rule().padding(.vertical, 2)
    VStack(spacing: 10) {
      Button(AccountText.signOut) { signOut(false) }.buttonStyle(WoodButton()).frame(maxWidth: .infinity)
        .accessibilityIdentifier("account-signout")
      // asks first (the web's #409), as DELETE ACCOUNT does
      Button(AccountText.signOutEverywhere) { model.accountSheet = .confirmSignOutAll }
        .buttonStyle(WoodButton()).frame(maxWidth: .infinity)
        .accessibilityIdentifier("account-signout-all")
      Button(AccountText.download) { download() }.buttonStyle(WoodButton()).frame(maxWidth: .infinity)
    }
    QuietButton(AccountText.remove) { model.accountSheet = .confirmDelete }
  }

  private func run(_ fn: @escaping @MainActor () async throws -> Void) {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await fn()
        said = ""
      } catch {
        said = AccountWords.of(error)
      }
    }
  }

  private func signOut(_ everywhere: Bool) {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.signOut(everywhere: everywhere)
        said = everywhere ? "Signed out on every device." : "Signed out."
      } catch {
        // the device is signed out whatever the api said
        said = everywhere ? AccountWords.of(error) : "Signed out."
      }
    }
  }

  private func download() {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        let text = try await model.account.api.exportData()
        let url = URL.temporaryDirectory.appending(path: "throwing-wood-account.json")
        try Data(text.text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        exported = ExportedData(url: url)
        said = ""
      } catch {
        said = AccountWords.of(error)
      }
    }
  }
}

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

struct DeleteAccountCard: View {
  let model: GameModel
  @State private var said = ""
  @State private var busy = false
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.removeTitle).cardTitle()
        Text(AccountText.removeLead).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        Button(AccountText.remove) { remove() }.buttonStyle(WoodButton())
          .accessibilityIdentifier("account-delete-confirm")
      } trailing: {
        Button(AccountText.keep) { model.backToProfile() }.buttonStyle(WoodButton(accent: true))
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
        model.backToProfile()
      } catch {
        said = AccountWords.of(error)
      }
    }
  }
}

/// SIGN OUT EVERYWHERE's question (the web's confirmSignOutAll, #409): STAY SIGNED IN the
/// default, SIGN OUT EVERYWHERE the go.
struct SignOutAllCard: View {
  let model: GameModel
  @State private var said = ""
  @State private var busy = false
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.everywhereTitle).cardTitle()
        Text(AccountText.everywhereLead).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        Button(AccountText.stay) { model.backToProfile() }.buttonStyle(WoodButton())
          .accessibilityIdentifier("signout-all-no")
      } trailing: {
        Button(AccountText.signOutEverywhere) { signOutAll() }.buttonStyle(WoodButton(accent: true))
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
        model.signOutAllFailed = AccountText.everywhereFailed(AccountWords.of(error))
      }
      model.backToProfile()
    }
  }
}

// MARK: - Signing in

/// Email (SEND stays off until the address looks right), the newsletter (unticked), then
/// the six-digit code.
struct SignInCardView: View {
  let model: GameModel
  @State private var email = ""
  @State private var newsletter = false
  @State private var code = ""
  @State private var stage = Stage.email
  @State private var said = ""
  @State private var busy = false
  @FocusState private var focus: Field?
  enum Stage { case email, code }
  enum Field { case email, code }

  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        switch stage {
        case .email:
          Text(AccountText.sheetTitle).cardTitle()
          Text(AccountText.sheetLead).helperText()
          Text(AccountText.email).labelStyle().accessibilityHidden(true)
          TextField(AccountText.email, text: $email)
            .textFieldStyle(.roundedBorder).font(bodyFont(17, relativeTo: .body))
            .keyboardType(.emailAddress).textContentType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .submitLabel(.send).onSubmit(send)
            .focused($focus, equals: .email)
            .accessibilityIdentifier("signin-email")
          CheckRow(label: AccountText.newsletter, on: $newsletter, id: "signin-newsletter")
        case .code:
          Text(AccountText.codeTitle).cardTitle()
          Text(AccountText.codeLead(email.trimmingCharacters(in: .whitespaces))).helperText()
          Text(AccountText.code).labelStyle().accessibilityHidden(true)
          TextField(AccountText.code, text: $code)
            .textFieldStyle(.roundedBorder).font(bodyFont(22, .bold, relativeTo: .title3))
            .keyboardType(.numberPad).textContentType(.oneTimeCode)
            .focused($focus, equals: .code)
            .accessibilityIdentifier("signin-code")
            .onChange(of: code) { _, typed in
              if AccountInput.validCode(typed), !busy { verify() }
            }
          QuietButton(AccountText.newCode) {
            stage = .email
            code = ""
            said = ""
          }
        }
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        QuietButton(AccountText.back) {
          if stage == .code {
            stage = .email
            said = ""
          } else {
            // back to whatever was under it: home, Settings or the badge moment
            model.closeAccountSheet()
          }
        }
      } trailing: {
        switch stage {
        case .email:
          Button(action: send) { Text(AccountText.send).frame(minWidth: 96) }
            .buttonStyle(WoodButton(accent: true))
            .disabled(busy || !AccountInput.canSend(email: email))
            .accessibilityIdentifier("signin-send")
        case .code:
          Button(action: verify) { Text(AccountText.verify).frame(minWidth: 96) }
            .buttonStyle(WoodButton(accent: true))
            .disabled(busy || !AccountInput.validCode(code))
            .accessibilityIdentifier("signin-verify")
        }
      }
    }
    .onAppear { focus = .email }
  }

  private func send() {
    guard !busy, AccountInput.canSend(email: email) else { return }
    busy = true
    said = "Sending..."
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.api.start(email: email, newsletter: newsletter)
        said = ""
        code = ""
        stage = .code
        focus = .code
      } catch {
        said = AccountWords.of(error)
      }
    }
  }

  private func verify() {
    guard !busy, AccountInput.validCode(code) else { return }
    busy = true
    said = "Signing in..."
    Task { @MainActor in
      defer { busy = false }
      do {
        let (account, made) = try await model.account.api.verified(email: email, code: code)
        if made { AppCounter.shared.count(.action(.accountCreated)) }
        model.account.signedIn(account)
        said = ""
        // a first sign-in makes the card at once (the web's onSignedIn)
        model.accountSheet = account.card == nil ? .card(first: true) : nil
        if model.accountSheet == nil { model.closeAccountSheet() }
      } catch {
        said = AccountWords.of(error)
        if (error as? PitchError)?.code == "expired" { code = "" }
      }
    }
  }
}

// MARK: - The player card

/// The card: the name picker (the Names board; generated, never typed), the 28 avatars, a city picked
/// from the api's search, if the player likes (REMOVE takes it off). SAVE is on once an
/// avatar is picked.
struct PlayerCardEditor: View {
  let model: GameModel
  let first: Bool
  /// The name picker, as Settings has it (the web's card uses its nameBuilder).
  @State private var row: NamePickerModel?
  /// (3.0, `social.typedNames`) the typed name, and whether it shows in place of the picker.
  @State private var typed: TypedNameModel?
  @State private var typing = false
  @State private var king: String?
  @State private var city: AccountCity?
  @State private var search = ""
  @State private var found: [AccountCity] = []
  @State private var searching: Task<Void, Never>?
  @State private var none = false
  @State private var said = ""
  @State private var busy = false

  var body: some View {
    CardScreen(width: 440) {
      VStack(alignment: .leading, spacing: 12) {
        Text(AccountText.cardTitle).cardTitle()
        Text(AccountText.cardLead).helperText()
        Text(AccountText.name).labelStyle().accessibilityHidden(true)
        if typing, let typed {
          TypedNameField(model: typed, label: "Your name", id: "card-name-typed")
        } else if let row {
          NamePickerView(picker: row, size: 26)
        }
        if typed != nil { TypedSwap(typing: $typing, id: "card-name-swap") }
        Text(AccountText.king).labelStyle().accessibilityHidden(true)
        kings
        Text(AccountText.city).labelStyle().accessibilityHidden(true)
        Text(AccountText.cityOptional).helperText()
        cityPicker
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        QuietButton(first ? AccountText.later : AccountText.back) {
          if first { model.closeAccountSheet() } else { model.backToProfile() }
        }
      } trailing: {
        Button(action: save) { Text(AccountText.save).frame(minWidth: 96) }
          .buttonStyle(WoodButton(accent: true))
          .disabled(busy || king == nil || row == nil)
          .accessibilityIdentifier("card-save")
      }
    }
    .onAppear(perform: start)
  }

  private func start() {
    guard row == nil, let names = model.offline?.names else { return }
    let card = model.account.account?.card
    // a typed card name (3.0) opens on the field; a generated one on the picker
    let cardTyped = card.map { !names.passes(.player, $0.name) } ?? false
    row = NamePickerModel(
      names: names, kind: .player, text: cardTyped ? model.name : (card?.name ?? model.name), label: "Your name")
    if model.socialOn(.typedNames) {
      typed = TypedNameModel(names: names, kind: .player, text: cardTyped ? card?.name ?? "" : "")
      typing = cardTyped
    }
    #if targetEnvironment(simulator)
      // the review pictures (TYPED_REVIEW typed or refused; invented names, no api asked)
      if let mode = ProcessInfo.processInfo.environment["TYPED_REVIEW"], let typed {
        typing = true
        typed.text = mode == "refused" ? "Grumpy Gus" : "Sunny Sam"
        if mode == "refused" {
          _ = typed.refused(NameRefusal(why: "judged", suggestions: ["Sunny Gus", "Happy Gus", "Gus the Great"]))
        }
      }
    #endif
    king = card.map { Art.avatarId($0.king) }
    city = card?.city
  }

  /// Any of the 28 avatars (Jamie, 2026-12-09), three to a row: a scene's king, kubb and
  /// baton, Techno's B kubb last (the web's king-picker.js, `Art.avatarChoices`).
  private var kings: some View {
    let all = Array(Art.avatarChoices.enumerated())
    return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
      ForEach(all, id: \.offset) { i, choice in
        let on = king == choice.id
        Button {
          king = choice.id
        } label: {
          VStack(spacing: 4) {
            AvatarPicture(king: choice.id, size: 72).padding(.top, 8)
            Text(choice.name).font(bodyFont(14, .bold, relativeTo: .subheadline))
              // two lines at 14 pt, off the tile's edges (QA 2026-12-10: "Camping kubb"
              // touched them)
              .lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
              .padding(.horizontal, 6)
              .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
              .frame(maxWidth: .infinity, minHeight: 40)
              .background(on ? Color.woodInk : Color.clear)
          }
          .frame(maxWidth: .infinity)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .clipShape(RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(
            RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: on ? TW.line : TW.chipLine))
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.name)
        .accessibilityValue(SegmentWords.value(index: i, count: all.count, selected: on))
        .accessibilityIdentifier("card-king-\(choice.id)")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(AccountText.king)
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
      }
    }
  }

  @ViewBuilder private var citySearch: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField(AccountText.cityPrompt, text: $search)
        .textFieldStyle(.roundedBorder).font(bodyFont(17, relativeTo: .body))
        .textContentType(.addressCity).autocorrectionDisabled()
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
        .buttonStyle(.plain)
      }
      Color.clear.frame(height: 1).id("city-results")
    }
  }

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
    if typing, let typed, !typed.check() { return }
    guard let name = typing ? typed?.clean : row?.text else { return }
    busy = true
    said = "Saving..."
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.saveCard(name: name, king: king, city: city)
        said = ""
        if first { model.closeAccountSheet() } else { model.backToProfile() }
      } catch let refusal as NameRefusal {
        // a typed name the api refused: said under the field, with its suggestions; when
        // it sends the player back to the picker, said here
        if let typed, typing, typed.refused(refusal) {
          typing = false
          said = refusal.words
        } else if !typing {
          said = refusal.words
        } else {
          said = ""
        }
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
    if account.isOn, account.signedIn { Task { await cards.ensure() } }
    return PitchCards(current: { cards.current() }, renew: { await cards.renew() })
  }
}
