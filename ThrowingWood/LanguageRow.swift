import KubbPitch
import KubbRenderer
import SwiftUI

/// The choice follows the player when signed in and stays on this device
/// for a guest. Hold the session number while the menu is open.
struct LanguageRow: View {
  let language: LanguageSettings
  /// Opens the form for a wrong translation (TranslationReport).
  let wrong: () -> Void

  var body: some View {
    let session = language.session
    let words = language.words
    let current = words.languageName(language.selection)
    VStack(alignment: .leading, spacing: 0) {
      Menu {
        ForEach(GameLanguage.choices, id: \.self) { choice in
          Button {
            if session == language.session { language.select(choice) }
          } label: {
            if language.selection == choice {
              Label(words.languageName(choice), systemImage: "checkmark")
            } else {
              Text(words.languageName(choice))
            }
          }
          .accessibilityIdentifier("settings-language-" + (choice?.rawValue ?? "auto"))
        }
      } label: {
        SetRow(label: words.languageTitle, value: current, id: "language-row", rule: false, action: nil)
      }
      // our row on the Mac too, not the system's grey pop-up button without its value
      .menuStyle(.button).buttonStyle(.plain)
      .disabled(language.saving)
      .accessibilityLabel(words.languageTitle)
      .accessibilityValue(current)
      .accessibilityIdentifier("settings-language")
      Text(language.languageStatus).font(bodyFont(15, relativeTo: .callout))
        .foregroundStyle(language.failed ? Color.woodInk : Color.woodMuted)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.bottom, 10)
        .accessibilityIdentifier("settings-language-status")
      if language.effective != .en {
        SetRow(label: gameText("Does a translation sound wrong? Tell us."), value: "", id: "settings-wrong",
          action: wrong)
      }
    }
    .id(session)
  }
}
