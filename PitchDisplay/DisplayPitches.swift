import KubbPitch
import KubbRenderer
import SwiftUI

// Where a big screen belongs (docs/TVOS.md "Watch a pitch"): the first choice, the search
// for a pitch, and the PIN at its door. Shared by the Apple TV and the pitch display of the
// iPad and the Mac.

@MainActor enum ScreenPitchWords {
  static var title: String { gameText("Where do you play?") }
  static var lead: String { gameText("Pick a pitch, and this \(DisplayDevice.word) shows every game played there.") }
  static var watch: String { gameText("WATCH A PITCH") }
  static var make: String { gameText("MAKE ONE FOR THIS \(DisplayDevice.word.uppercased())") }
  static var makeLine: String { gameText("A pitch of its own, for anyone who scans the code.") }
  static var change: String { gameText("CHANGE PITCH") }
  static var backTo: String { gameText("BACK TO THE PITCH") }
  static var find: String { gameText("Find your pitch") }
  static var search: String { gameText("SEARCH") }
  static var none: String { gameText("No pitch found. Try its code or its #tag.") }
}

/// The first choice, on a screen that has never watched a pitch.
struct DisplayFirstChoice<Focus: Hashable>: View {
  let model: DisplayModel
  let focus: FocusState<Focus?>.Binding
  let watchSpot: Focus, makeSpot: Focus
  let find: () -> Void
  var body: some View {
    DisplayPlate {
      VStack(alignment: .leading, spacing: 26) {
        Text(ScreenPitchWords.title).font(bigDisplay(88)).foregroundStyle(Color.displayInk)
          .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
        Text(ScreenPitchWords.lead).font(bigText(32)).foregroundStyle(Color.displayInk)
          .fixedSize(horizontal: false, vertical: true)
        DisplayButton(title: ScreenPitchWords.watch, go: true, action: find)
          .focused(focus, equals: watchSpot)
          .accessibilityIdentifier("tv-watch-pitch")
        DisplayButton(title: ScreenPitchWords.make, small: true) { model.keepToOwn() }
          .focused(focus, equals: makeSpot)
          .accessibilityIdentifier("tv-make-pitch")
        Text(ScreenPitchWords.makeLine).font(bigText(26)).foregroundStyle(Color.displayMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(width: 760, alignment: .leading)
    }
    .remoteSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-first-choice")
  }
}

/// The pitches by name, code or #tag: the ones people are on first, as the api ranks them.
struct DisplayFindPitch: View {
  let model: DisplayModel
  let close: () -> Void
  @State private var text = ""
  @State private var found: [ScreenPitch] = []
  @State private var said = PickWords.loading
  @State private var asked = 0
  private enum Spot: Hashable { case field, row(String), make, close }
  @FocusState private var focus: Spot?

  var body: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 22) {
          Text(ScreenPitchWords.find).font(bigDisplay(72)).foregroundStyle(Color.displayInk)
            .accessibilityAddTraits(.isHeader)
          TextField(PickWords.field, text: $text)
            .font(bigText(32)).autocorrectionDisabled().textInputAutocapitalization(.never)
            .submitLabel(.search)
            .onSubmit { asked += 1 }
            .focused($focus, equals: .field)
            .accessibilityIdentifier("tv-find-field")
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
              if !said.isEmpty {
                Text(said).font(bigText(30)).foregroundStyle(Color.displayInk).padding(.vertical, 20)
                  .accessibilityIdentifier("tv-find-said")
              }
              ForEach(found, id: \.code) { pitch in
                Button {
                  model.keepTo(pitch)
                  close()
                } label: { Row(pitch: pitch) }
                .buttonStyle(BareButton())
                .focused($focus, equals: .row(pitch.code))
                .accessibilityLabel([pitch.title ?? PickWords.aPitch, pitch.name == nil ? nil : pitch.tag].compactMap { $0 }.joined(separator: ", "))
                .accessibilityIdentifier("tv-pitch-" + pitch.code)
              }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
          }
          .frame(maxHeight: .infinity)
          .remoteSection()
          HStack(spacing: 30) {
            DisplayButton(title: ScreenPitchWords.make, small: true) {
              model.keepToOwn()
              close()
            }
            .focused($focus, equals: .make)
            .accessibilityIdentifier("tv-find-make")
            DisplayButton(title: DisplayWords.back, small: true, action: close)
              .focused($focus, equals: .close)
              .accessibilityIdentifier("tv-find-close")
          }
          .remoteSection()
        }
        .frame(width: 1100, height: 860, alignment: .topLeading)
      }
    }
    .task(id: asked) { await look() }
    .onAppear { focus = .field }
    .onChange(of: focus) { model.someoneHere() }
    .onRemoteExit(close)
  }

  private func look() async {
    (found, said) = ([], PickWords.loading)
    do {
      let pitches = try await model.find(text)
      guard !Task.isCancelled else { return }
      (found, said) = (pitches, pitches.isEmpty ? ScreenPitchWords.none : "")
      // a code's or a tag's one pitch is what was looked for
      if !text.isEmpty, let first = pitches.first { focus = .row(first.code) }
    } catch {
      guard !Task.isCancelled else { return }
      said = PickWords.failed
    }
  }

  private struct Row: View {
    let pitch: ScreenPitch
    @Environment(\.isFocused) private var focused
    var body: some View {
      HStack(spacing: 24) {
        Text(pitch.title ?? PickWords.aPitch).font(bigDisplay(44)).lineLimit(1).minimumScaleFactor(0.6)
        Spacer(minLength: 0)
        if pitch.name != nil, let tag = pitch.tag { Text(tag).font(bigText(26, .bold)) }
      }
      .foregroundStyle(Color.displayInk)
      .padding(.horizontal, 24).padding(.vertical, 14)
      .background(RoundedRectangle(cornerRadius: 12).fill(focused ? Color.displayGo : Color.displayPaper))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: focused ? 6 : 3))
    }
  }
}

/// The PIN at the door of the pitch this screen was pointed at, typed with the remote.
struct DisplayPinPad<Page: Hashable>: View {
  let model: DisplayModel
  let gate: PinGate
  /// The start's own focus, which lands on the first number.
  var page: FocusState<Page?>.Binding
  let first: Page
  private enum Spot: Hashable { case digit(Int), delete, join }
  @FocusState private var focus: Spot?
  var body: some View {
    DisplayPlate {
      VStack(spacing: 24) {
        Text(gate.title).font(bigDisplay(64)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
        Text(gate.said ?? (gate.name == nil ? gate.has : "\(PinWords.title). \(gate.has)")).font(bigText(30, .bold)).foregroundStyle(Color.displayInk)
          .accessibilityIdentifier("tv-pin-said")
        HStack(spacing: 18) {
          let typed = Array(gate.digits)
          ForEach(0..<4, id: \.self) { i in
            Text(i < typed.count ? String(typed[i]) : " ").font(bigDisplay(64)).foregroundStyle(Color.displayInk)
              .frame(width: 92, height: 104)
              .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: 4))
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PinWords.boxes).accessibilityValue(gate.spokenValue)
        .accessibilityIdentifier("tv-pin-boxes")
        VStack(spacing: 14) {
          row([1, 2, 3, 4, 5])
          row([6, 7, 8, 9, 0])
        }
        .remoteSection()
        HStack(spacing: 24) {
          DisplayButton(title: "⌫", small: true) { press(.delete) }
            .focused($focus, equals: .delete)
            .accessibilityLabel(gameText("Delete")).accessibilityIdentifier("tv-pin-delete")
          TimelineView(.periodic(from: .now, by: 1)) { time in
            DisplayButton(title: PinWords.join, go: true) {
              model.someoneHere()
              gate.join()
            }
            .disabled(!gate.canJoin(now: time.date))
            .focused($focus, equals: .join)
            .accessibilityIdentifier("tv-pin-join")
          }
        }
        .remoteSection()
      }
      .frame(width: 760)
    }
    .onChange(of: gate.digits) { _, now in if now.count == 4 { focus = .join } }
    // a wrong one: back to the numbers, where the next starts it over
    .onChange(of: gate.wrongs) { focus = .digit(1) }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-pin")
  }
  private func press(_ key: PinGate.Key) {
    model.someoneHere()
    gate.press(key)
  }
  private func row(_ digits: [Int]) -> some View {
    HStack(spacing: 14) {
      ForEach(digits, id: \.self) { d in
        let key = DisplayButton(title: String(d), small: true) { press(.digit(d)) }
          .focused($focus, equals: .digit(d))
          .accessibilityIdentifier("tv-pin-\(d)")
        if d == 1 { key.focused(page, equals: first) } else { key }
      }
    }
  }
}
