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
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(gameText("Sign-in methods")).cardTitle()
        if let account = model.account.account, account.id == id {
          Text([account.card?.name, account.tag].compactMap { $0 }.joined(separator: " ")).helperText()
          switch step {
          case .methods: methods(account)
          case .steamEntry:
            Text(gameText("Enter the code shown in the game on Steam.")).helperText()
            TextField("STEAM-K7QM-3RXT", text: $steamInput).textFieldStyle(.roundedBorder)
              .keyboardType(.asciiCapable).textInputAutocapitalization(.characters)
              .autocorrectionDisabled().accessibilityLabel(gameText("Steam code")).accessibilityIdentifier("steam-code")
            Button(gameText("Next")) {
              guard let code = SteamPairCode(steamInput) else {
                message = gameText("Use the Steam code with two groups of four letters or numbers.")
                return
              }
              message = ""
              step = .steamReview(code)
            }.buttonStyle(WoodButton(accent: true)).disabled(steamInput.isEmpty)
          case .steamReview(let code):
            Text(verbatim: code.value).font(.headline.monospaced())
            Text(gameText("Check that the code matches the Steam game in front of you. Only approve a request you started.")).helperText()
            Text(gameText("Once linked, that Steam user can sign in as this player again.")).helperText()
            QuietButton(gameText("Switch player")) {
              run {
                guard model.account.account?.id == id else { throw PitchError("account-changed") }
                try? await model.account.signOut()
                if !model.account.signedIn { model.accountSheet = .signIn }
              }
            }
            if account.linked.contains("steam") || account.tag == nil {
              Text(gameText("Check your player and Steam link in Settings before trying again.")).helperText()
            }
            Button(gameText("Approve")) { approve(code) }
              .buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("steam-approve")
              .disabled(!model.socialOn(.steamPair) || account.linked.contains("steam") || account.tag == nil)
          case .steamPending(let code, let expiry):
            Text(verbatim: code.value).font(.headline.monospaced())
            if let expiry {
              Text(gameText("Approved on this device. Finish by \(expiry.formatted(date: .omitted, time: .shortened)).")).helperText()
            } else {
              Text(gameText("We couldn’t verify approval. Check the game.")).helperText()
            }
            Text(gameText("Check the player and Steam user on your game screen. Choose Link Steam there to finish.")).helperText()
            Button(gameText("Cancel request")) {
              run {
                try await model.account.cancelSteam(player: id, code: code)
                steamInput = ""
                step = .methods
                message = gameText("Request cancelled. No link was made.")
              }
            }.buttonStyle(WoodButton()).accessibilityIdentifier("steam-cancel")
          case .apple:
            AppleAccess(model: model, player: account, active: $active) {
              step = .methods
              message = gameText("Apple linked.")
            }
          case .email:
            Text(gameText("Enter another address you can use without Apple. We’ll send a code to verify it. Your newsletter choice stays the same."))
              .helperText()
            TextField(gameText("Recovery email"), text: $email).textFieldStyle(.roundedBorder)
              .keyboardType(.emailAddress).textContentType(.emailAddress)
              .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(gameText("Send code")) {
              run {
                try await model.account.recovery(player: id, email: email)
                code = ""
                step = .code
              }
            }.buttonStyle(WoodButton(accent: true))
              .disabled(!AccountInput.validEmail(email) || account.email == email.trimmingCharacters(in: .whitespaces).lowercased())
          case .code:
            Text(gameText("Enter the six digits we sent to \(email).")).helperText()
            TextField(gameText("Verification code"), text: $code).textFieldStyle(.roundedBorder)
              .keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button(gameText("Verify email")) {
              run {
                try await model.account.recovery(player: id, email: email, code: code)
                code = ""
                step = .methods
                message = gameText("Recovery email verified.")
              }
            }.buttonStyle(WoodButton(accent: true)).disabled(!AccountInput.validCode(code))
          case .disconnect(let method):
            Text(gameText("Disconnect \(method.capitalized)? This signs out devices that use \(method.capitalized). Your games, card and chips stay with this player."))
              .helperText()
            Button(gameText("Disconnect \(method.capitalized)")) {
              run {
                try await model.account.disconnect(player: id, method: method)
                step = .methods
                message = gameText("\(method.capitalized) disconnected.")
              }
            }.buttonStyle(WoodButton())
          }
          AccountStatus(text: message)
        } else {
          Text(gameText("The signed-in player changed.")).helperText()
        }
      }.disabled(busy)
    } buttons: {
      QuietButton(backLabel) {
        if step == .methods || model.account.account?.id != id { model.closeAccountSheet() }
        else {
          step = step == .code ? .email : .methods
          steamInput = ""
          active = false
          message = ""
        }
      }.disabled(busy)
    }
  }

  private var backLabel: String {
    switch step {
    case .methods, .steamPending: gameText("Done")
    case .steamEntry, .steamReview: gameText("Cancel")
    default: gameText("Back")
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
    if account.emailDisabled { Text(gameText("Email forwarding is off for this player.")).helperText() }
    else { address(gameText("Sign-in email"), account.email) }
    if let backup = account.recoveryEmail { address(gameText("Recovery email"), backup) }
    if account.appleInactive { Text(gameText("Apple sign-in is paused.")).helperText() }
    if let pending = model.account.pendingSteam {
      Button(gameText("Review Steam request")) {
        message = ""
        step = .steamPending(pending.code, pending.expires)
      }.buttonStyle(WoodButton()).accessibilityIdentifier("review-steam")
    } else if model.socialOn(.steamPair) && !account.linked.contains("steam") {
      Button(gameText("Link Steam")) {
        message = ""
        steamInput = ""
        step = .steamEntry
      }.buttonStyle(WoodButton()).accessibilityIdentifier("link-steam")
    }
    if model.appleLink && !account.linked.contains("apple") {
      Button(gameText("Link Apple")) { message = ""; step = .apple }
        .buttonStyle(WoodButton()).accessibilityIdentifier("link-apple")
    }
    if model.socialOn(.accountRecovery) {
      if account.recoveryEmail == nil {
        Button(gameText("Add recovery email")) { message = ""; step = .email }
          .buttonStyle(WoodButton()).accessibilityIdentifier("recovery-add")
      }
      ForEach(["apple", "steam"].filter { account.linked.contains($0) }, id: \.self) { method in
        Button(gameText("Manage \(method.capitalized)")) {
          run {
            try await model.account.checkDisconnect(player: id, method: method)
            step = .disconnect(method)
          }
        }.buttonStyle(WoodButton())
      }
    }
  }

  private func address(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading) {
      HStack {
        Text(label).labelStyle()
        Spacer()
        QuietButton(gameText("Copy")) {
          UIPasteboard.general.string = value
          message = gameText("Email copied.")
        }
      }
      Text(verbatim: value).helperText().textSelection(.enabled)
    }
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
