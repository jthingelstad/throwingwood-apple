import KubbPitch
import SwiftUI

/// Typing a name (3.0; the web's src/ui/typed-name.js): only while `social.typedNames` is
/// on and only for a signed-in player, their own name (the player card) and a lasting
/// pitch's name (making it). The picker stays the easy way; TYPE A NAME is beside it.
///
/// Two checks: the engine's shape as the player types (`Names.typed`), said under the
/// field in the api's own words, and the api's verdict on SAVE or MAKE THE PITCH. A refusal
/// is said under the field, with up to three family-friendly names close to it to take;
/// `picker` sends the player back to the picker.
@MainActor @Observable final class TypedNameModel {
  let names: Names
  let kind: TypedKind
  var text: String {
    didSet {
      if text.count > TypedWords.max { text = String(text.prefix(TypedWords.max)) }
      if text != oldValue { live() }
    }
  }
  private(set) var said = TypedWords.hint
  private(set) var suggestions: [String] = []
  /// What the field says with nothing typed, in place of the usual hint (the web's
  /// `hint`: Make a pitch says what an empty name means).
  let hint: String?
  /// The caller's own words for some of the reasons (the web's `why`: the profile's).
  let why: [String: String]

  init(names: Names, kind: TypedKind, text: String = "", hint: String? = nil, why: [String: String] = [:]) {
    self.names = names
    self.kind = kind
    self.text = text
    self.hint = hint
    self.why = why
    live()
  }

  /// The engine's answer for what is in the box; nil with nothing typed.
  private var shape: TypedCheck? {
    text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : names.typed(kind, text)
  }
  private func live() {
    suggestions = []
    said = shape == nil ? (hint ?? TypedWords.hint) : own(shape) ?? TypedWords.live(shape)
  }
  /// The caller's words for a refused shape, when it has any for it.
  private func own(_ check: TypedCheck?) -> String? {
    guard let check, !check.ok else { return nil }
    return why[check.why ?? "never"]
  }
  /// The clean text, or nil when it does not pass the shape.
  var clean: String? {
    guard let r = shape, r.ok else { return nil }
    return r.text ?? text
  }
  /// True when the shape passes; else says why.
  func check() -> Bool {
    if let r = shape, r.ok { return true }
    said = own(shape) ?? shape.map { TypedWords.why[$0.why ?? ""] ?? TypedWords.never } ?? (TypedWords.why["short"] ?? "")
    return false
  }
  /// The api's refusal, said here with its suggestions; true when it sends the player
  /// back to the picker.
  @discardableResult func refused(_ r: NameRefusal) -> Bool {
    said = why[r.why] ?? r.words
    suggestions = r.suggestions
    return r.picker
  }
  func take(_ name: String) {
    text = name
  }
}

struct TypedNameField: View {
  @Bindable var model: TypedNameModel
  let label: String
  var id = "typed-name"
  /// Focused as it appears (the card's TYPE A NAME); not on the making card, where the
  /// name is optional and the keyboard would cover the scene.
  var focusFirst = true
  /// The empty field's example, in place of the kind's own prompt (the web's `placeholder`).
  var placeholder: String? = nil
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      TextField(placeholder ?? TypedWords.placeholder(model.kind), text: $model.text,
        prompt: fieldPrompt(placeholder ?? TypedWords.placeholder(model.kind)))
        .font(bodyFont(18, relativeTo: .body))
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled()
        .textContentType(.nickname)
        .submitLabel(.done)
        .focused($focused)
        .padding(.horizontal, 12).frame(minHeight: TW.touch)
        .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .accessibilityLabel(label)
        .accessibilityIdentifier("\(id)-field")
      Text(model.said).helperText().fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("\(id)-said")
      if !model.suggestions.isEmpty {
        Text(TypedWords.suggest).helperText()
        FlowChips(model.suggestions) { name in
          Button(name) { model.take(name) }
            .buttonStyle(WoodButton(side: 10))
            .accessibilityLabel(TypedWords.take(name))
            .accessibilityIdentifier("\(id)-chip")
        }
      }
    }
    .onAppear { if focusFirst { focused = true } }
  }
}

/// The suggestions, wrapping as words do.
private struct FlowChips<Content: View>: View {
  let items: [String]
  let content: (String) -> Content
  init(_ items: [String], @ViewBuilder content: @escaping (String) -> Content) {
    self.items = items
    self.content = content
  }
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) { ForEach(items, id: \.self, content: content) }
      VStack(alignment: .leading, spacing: 8) { ForEach(items, id: \.self, content: content) }
    }
  }
}
