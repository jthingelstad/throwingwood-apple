import KubbPitch
import SwiftUI
import UIKit

extension Account {
  var methodsLabel: String {
    var parts: [String] = []
    if !emailDisabled || recoveryEmail != nil { parts.append("Email") }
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
  enum Step: Equatable { case methods, apple, email, code, disconnect(String) }
  @State private var step = Step.methods
  @State private var email = ""
  @State private var code = ""
  @State private var message = ""
  @State private var busy = false
  @State private var active = false

  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text("Sign-in methods").cardTitle()
        if let account = model.account.account, account.id == id {
          Text([account.card?.name, account.tag].compactMap { $0 }.joined(separator: " ")).helperText()
          switch step {
          case .methods: methods(account)
          case .apple:
            AppleAccess(model: model, player: account, active: $active) {
              step = .methods
              message = "Apple linked."
            }
          case .email:
            Text("Enter another address you can use without Apple. We’ll send a code to verify it. Your newsletter choice stays the same.")
              .helperText()
            TextField("Recovery email", text: $email).textFieldStyle(.roundedBorder)
              .keyboardType(.emailAddress).textContentType(.emailAddress)
              .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Send code") {
              run {
                try await model.account.recovery(player: id, email: email)
                code = ""
                step = .code
              }
            }.buttonStyle(WoodButton(accent: true))
              .disabled(!AccountInput.validEmail(email) || account.email == email.trimmingCharacters(in: .whitespaces).lowercased())
          case .code:
            Text("Enter the six digits we sent to \(email).").helperText()
            TextField("Verification code", text: $code).textFieldStyle(.roundedBorder)
              .keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button("Verify email") {
              run {
                try await model.account.recovery(player: id, email: email, code: code)
                code = ""
                step = .methods
                message = "Recovery email verified."
              }
            }.buttonStyle(WoodButton(accent: true)).disabled(!AccountInput.validCode(code))
          case .disconnect(let method):
            Text("Disconnect \(method.capitalized)? This signs out devices that use \(method.capitalized). Your games, card and chips stay with this player.")
              .helperText()
            Button("Disconnect \(method.capitalized)") {
              run {
                try await model.account.disconnect(player: id, method: method)
                step = .methods
                message = "\(method.capitalized) disconnected."
              }
            }.buttonStyle(WoodButton())
          }
          AccountStatus(text: message)
        } else {
          Text("The signed-in player changed.").helperText()
        }
      }.disabled(busy)
    } buttons: {
      QuietButton(step == .methods ? "Done" : "Back") {
        if step == .methods || model.account.account?.id != id { model.closeAccountSheet() }
        else {
          step = step == .code ? .email : .methods
          active = false
          message = ""
        }
      }.disabled(busy)
    }
  }

  @ViewBuilder private func methods(_ account: Account) -> some View {
    if account.emailDisabled { Text("Email forwarding is off for this player.").helperText() }
    else { address("Sign-in email", account.email) }
    if let backup = account.recoveryEmail { address("Recovery email", backup) }
    if account.appleInactive { Text("Apple sign-in is paused.").helperText() }
    if model.appleLink && !account.linked.contains("apple") {
      Button("Link Apple") { message = ""; step = .apple }
        .buttonStyle(WoodButton()).accessibilityIdentifier("link-apple")
    }
    if model.socialOn(.accountRecovery) {
      if account.recoveryEmail == nil {
        Button("Add recovery email") { message = ""; step = .email }
          .buttonStyle(WoodButton()).accessibilityIdentifier("recovery-add")
      }
      ForEach(["apple", "steam"].filter { account.linked.contains($0) }, id: \.self) { method in
        Button("Manage \(method.capitalized)") {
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
        QuietButton("Copy") {
          UIPasteboard.general.string = value
          message = "Email copied."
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
        case "email-required": message = "Sign in again by email, then return to Settings within ten minutes."
        case "independent-email": message = "Add a recovery email and sign in with it before disconnecting Apple."
        case "account-changed": message = "Check the player and email address. Each address can belong to one player."
        default: message = AccountWords.of(error)
        }
      }
    }
  }
}
