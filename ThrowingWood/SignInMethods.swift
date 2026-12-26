import KubbPitch
import SwiftUI
import UIKit

extension Account {
  var methodsLabel: String {
    var parts: [String] = []
    if !emailDisabled || recoveryEmail != nil { parts.append(gameText("Email")) }
    if linked.contains("apple") && !appleInactive { parts.append("Apple") }
    if linked.contains("steam") { parts.append("Steam") }
    return parts.joined(separator: ", ")
  }
}

/// Settings belongs to the player who opened this card, including across a
/// trip to Mail. Never apply a confirmation to a replacement session.
struct SignInMethodsCard: View {
  let model: GameModel
  let id: String
  enum Step: Equatable {
    case methods, apple, email, code, disconnect(String)
    case steamEntry, steamReview(SteamPairCode), steamPending(SteamPairCode, Date?)
  }
  @State private var steamInput = ""
  @State private var step = Step.methods
  @State private var email = ""
  @State private var code = ""
  @State private var message = ""
  @State private var busy = false
  @State private var active = false

  var body: some View {
    OverCard(title: title, id: "account-methods-card", closer: !busy, close: close) {
      VStack(alignment: .leading, spacing: 12) {
        if let account = model.account.account, account.id == id {
          steps(account)
          AccountStatus(text: message)
        } else {
          line(gameText("The signed-in player changed."))
        }
      }.disabled(busy)
    }
  }

  private var title: String {
    switch step {
    case .methods: gameText("Sign-in methods")
    case .apple: gameText("Link Apple")
    case .email: gameText("Recovery email")
    case .code: gameText("Check your email")
    case .disconnect(let method): gameText("Disconnect \(method.capitalized)") + "?"
    case .steamEntry, .steamReview, .steamPending: gameText("Link Steam")
    }
  }

  private func close() {
    guard !busy else { return }
    model.closeAccountSheet()
  }

  /// Back to the step before; from a code sent, to the address.
  private func back() {
    step = step == .code ? .email : .methods
    steamInput = ""
    active = false
    message = ""
  }

  /// The card's words: 16 in ink (the web's `.lk-recovery p`).
  private func line(_ words: String) -> some View {
    Text(words).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// A button across the card (the web's `BigButton`), the card's go one in gold.
  private func big(_ words: String, go: Bool = false, id: String = "", action: @escaping () -> Void) -> some View {
    Button(action: action) { Text(words).frame(maxWidth: .infinity) }
      .buttonStyle(WoodButton(accent: go, page: !go)).accessibilityIdentifier(id)
  }

  /// A field under its label (the web's `.lk-recovery label`).
  private func field(_ label: String, _ text: Binding<String>, id: String, prompt: String = "") -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(bodyFont(16, .bold, relativeTo: .body)).foregroundStyle(Color.woodInk).accessibilityHidden(true)
      TextField(label, text: text, prompt: fieldPrompt(prompt)).cardField().accessibilityIdentifier(id)
    }
  }

  @ViewBuilder private func steps(_ account: Account) -> some View {
    switch step {
    case .methods:
      line([account.card?.name, account.tag].compactMap { $0 }.joined(separator: " "))
      methods(account)
    case .steamEntry:
      line(gameText("Enter the code shown in the game on Steam."))
      field(gameText("Steam code"), $steamInput, id: "steam-code", prompt: "STEAM-K7QM-3RXT")
        .keyboardType(.asciiCapable).textInputAutocapitalization(.characters).autocorrectionDisabled()
      big(gameText("Cancel"), action: back)
      big(gameText("Next"), go: true) {
        guard let code = SteamPairCode(steamInput) else {
          message = gameText("Use the Steam code with two groups of four letters or numbers.")
          return
        }
        message = ""
        step = .steamReview(code)
      }.disabled(steamInput.isEmpty)
    case .steamReview(let code):
      Text(verbatim: code.value).font(.headline.monospaced())
      line(gameText("Check that the code matches the Steam game in front of you. Only approve a request you started."))
      line(gameText("Once linked, that Steam user can sign in as this player again."))
      if account.linked.contains("steam") || account.tag == nil {
        line(gameText("Check your player and Steam link in Settings before trying again."))
      }
      big(gameText("Switch player")) {
        run {
          guard model.account.account?.id == id else { throw PitchError("account-changed") }
          try? await model.account.signOut()
          if !model.account.signedIn { model.accountSheet = .signIn }
        }
      }
      big(gameText("Cancel"), action: back)
      big(gameText("Approve"), go: true, id: "steam-approve") { approve(code) }
        .disabled(!model.socialOn(.steamPair) || account.linked.contains("steam") || account.tag == nil)
    case .steamPending(let code, let expiry):
      Text(verbatim: code.value).font(.headline.monospaced())
      if let expiry {
        line(gameText("Approved on this device. Finish by \(expiry.formatted(date: .omitted, time: .shortened))."))
      } else {
        line(gameText("We couldn’t verify approval. Check the game."))
      }
      line(gameText("Check the player and Steam user on your game screen. Choose Link Steam there to finish."))
      big(gameText("Cancel request"), id: "steam-cancel") {
        run {
          try await model.account.cancelSteam(player: id, code: code)
          steamInput = ""
          step = .methods
          message = gameText("Request cancelled. No link was made.")
        }
      }
      big(gameText("Done"), action: back)
    case .apple:
      AppleAccess(model: model, player: account, active: $active) {
        step = .methods
        message = gameText("Apple linked.")
      }
      big(gameText("Back"), action: back)
    case .email:
      line(gameText("Enter another address you can use without Apple. We’ll send a code to verify it. Your newsletter choice stays the same."))
      field(gameText("Recovery email"), $email, id: "recovery-email")
        .keyboardType(.emailAddress).textContentType(.emailAddress)
        .textInputAutocapitalization(.never).autocorrectionDisabled()
      big(gameText("Back"), action: back)
      big(gameText("Send code"), go: true) {
        run {
          try await model.account.recovery(player: id, email: email)
          code = ""
          step = .code
        }
      }.disabled(!AccountInput.validEmail(email) || account.email == email.trimmingCharacters(in: .whitespaces).lowercased())
    case .code:
      line(gameText("Enter the six digits we sent to \(email)."))
      field(gameText("Verification code"), $code, id: "recovery-code")
        .keyboardType(.numberPad).textContentType(.oneTimeCode)
      big(gameText("Back"), action: back)
      big(gameText("Verify email"), go: true) {
        run {
          try await model.account.recovery(player: id, email: email, code: code)
          code = ""
          step = .methods
          message = gameText("Recovery email verified.")
        }
      }.disabled(!AccountInput.validCode(code))
    case .disconnect(let method):
      line(gameText("Disconnect \(method.capitalized)? This signs out devices that use \(method.capitalized). Your games, card and chips stay with this player."))
      big(gameText("Cancel"), action: back)
      big(gameText("Disconnect \(method.capitalized)")) {
        run {
          try await model.account.disconnect(player: id, method: method)
          step = .methods
          message = gameText("\(method.capitalized) disconnected.")
        }
      }
    }
  }

  private func approve(_ code: SteamPairCode) {
    run {
      guard model.socialOn(.steamPair) else { throw PitchError("unavailable") }
      do {
        let expiry = try await model.account.approveSteam(player: id, code: code)
        step = .steamPending(code, expiry)
      } catch let error as PitchError where ["timeout", "closed", "failed", "unexpected-reply"].contains(error.code) {
        // A lost response can still mean consent was recorded. Keep cancellation available.
        step = .steamPending(code, nil)
      }
    }
  }

  @ViewBuilder private func methods(_ account: Account) -> some View {
    if let pending = model.account.pendingSteam {
      big(gameText("Review Steam request"), go: true, id: "review-steam") {
        message = ""
        step = .steamPending(pending.code, pending.expires)
      }
    } else if model.socialOn(.steamPair) && !account.linked.contains("steam") {
      big(gameText("Link Steam"), go: true, id: "link-steam") {
        message = ""
        steamInput = ""
        step = .steamEntry
      }
    }
    if model.appleLink && !account.linked.contains("apple") {
      big(gameText("Link Apple"), go: true, id: "link-apple") { message = ""; step = .apple }
    }
    if account.emailDisabled {
      line(gameText("Email forwarding is off for this player."))
    } else {
      address(gameText("Sign-in email"), account.email)
    }
    if let backup = account.recoveryEmail {
      address(gameText("Recovery email"), backup)
    } else if model.socialOn(.accountRecovery) {
      line(gameText("Keep a way back to this player if you lose access to your sign-in email."))
      big(gameText("Add recovery email"), go: true, id: "recovery-add") { message = ""; step = .email }
    }
    if account.appleInactive { line(gameText("Apple sign-in is paused.")) }
    ForEach(account.manageable(model.socialOn), id: \.self) { method in
      big(gameText("Manage \(method.capitalized)"), id: "manage-\(method)") {
        run {
          try await model.account.checkDisconnect(player: id, method: method)
          step = .disconnect(method)
        }
      }
    }
  }

  /// An address in its box, with Copy beside its name (the web's `.lk-recovery-mail`).
  private func address(_ label: String, _ value: String) -> some View {
    let shape = RoundedRectangle(cornerRadius: 12)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Text(label).font(bodyFont(16, .bold, relativeTo: .body)).foregroundStyle(Color.woodInk)
        Spacer(minLength: 0)
        Button {
          UIPasteboard.general.string = value
          message = gameText("Email copied.")
        } label: {
          Text(gameText("Copy")).font(bodyFont(16, .bold, relativeTo: .body)).underline().foregroundStyle(Color.woodInk)
            .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.gamePlain)
      }
      Text(verbatim: value).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
    .padding(.horizontal, 15).padding(.bottom, 13).padding(.top, 1)
    .background(Color.woodField, in: shape)
    .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
  }

  private func run(_ action: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    message = ""
    Task { @MainActor in
      defer { busy = false }
      do { try await action() }
      catch {
        switch (error as? PitchError)?.code {
        case "pair-expired":
          steamInput = ""
          step = .methods
          message = gameText("This request is no longer available. Check Steam or start again. To remove a completed link, use Sign-in methods.")
        case "steam-linked":
          steamInput = ""
          step = .methods
          message = gameText("This player already has a Steam account.")
        case "email-required" where step != .methods && !steamInput.isEmpty:
          message = gameText("Sign in again with Apple or an email code, then check the player before approving.")
        case "email-required": message = gameText("Sign in again by email, then return to Settings within ten minutes.")
        case "independent-email": message = gameText("Add a recovery email and sign in with it before disconnecting Apple.")
        case "account-changed": message = gameText("Check the player and email address. Each address can belong to one player.")
        default: message = AccountWords.of(error)
        }
      }
    }
  }
}
