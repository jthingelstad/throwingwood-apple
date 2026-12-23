import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

/// Making a pitch (3.0, the pitch record; the web's src/ui/make-pitch.js and pitch.js
/// `showRecordCard`): START A PITCH, while accounts and `social.pitches` are on and the
/// newest engine fixes a pitch's own fields, opens this card before any join. Its scene,
/// name, who can find it and PIN are asked once and stay with the pitch; the api makes it
/// (`POST pitches`) and its code is joined. A guest makes a Quick Pitch (Invite only, no
/// place, no PIN, ending a day after everyone leaves), or signs in here for a lasting one.
/// Nothing is spun (web #408; Jamie, 2026-12-10: "the pitches should either be known by
/// their tag, or a name given to them. Never the name generator."): a lasting pitch's
/// maker may type a name while `social.typedNames` is on, or leave it empty, and the pitch
/// goes by its tag. A Quick Pitch has no name.
extension GameModel {
  /// START A PITCH: the making card where the record makes pitches, else a pitch as before.
  func startPitch() {
    // Only the explicit new-pitch action teaches. An incoming link, a
    // resumed match or a group move enters directly, even on first use.
    if HandMilestones.shared.shouldGuidePitch(creating: true, minor: Self.newestEngine?.minor) {
      showMode("lesson") { [weak self] in self?.makeNewPitch() }
    } else { makeNewPitch() }
  }

  private func makeNewPitch() {
    if recordMaking {
      making = MakingState(scene: lastPitchScene)
      makingReturn = screen
      screen = .makePitch
    } else {
      enter(.fresh(), create: true)
    }
  }

  /// The record makes pitches here (the web's `recordMaking`). Asked of the newest
  /// engine, which every new pitch plays, never the solo session's (a kept 1.13 match
  /// runs on the older one).
  var recordMaking: Bool {
    account.isOn && socialOn(.pitches) && Self.newestFixesPitch
  }

  /// The newest engine, booted once for the making card: every new pitch plays it,
  /// whichever engine the solo session holds. Its name, scene rows and `pitchFixed`.
  static let newestEngine: Engine? = try? Engine(appVersion: GameModel.version)
  static let newestOptions: SoloOptions? = newestEngine.flatMap { try? SoloOptions(engine: $0) }
  private static let newestFixesPitch: Bool = newestEngine.map { PitchController.fixesPitch($0) } ?? false

  /// The scene this maker picked last (the lobby's kept options'), Park when none.
  var lastPitchScene: String {
    SceneID.shown(OnlinePitch.lastScene())
  }

  /// CANCEL: back where START A PITCH was pressed.
  func cancelMaking() {
    making = nil
    screen = makingReturn == .makePitch ? .home : makingReturn
  }

  /// MAKE THE PITCH: the api makes it, then its code is joined as its maker's, carrying
  /// the record's fields and its PIN. Throws the card's own error (MakeWords.said).
  func makePitch(_ making: PitchMaking) async throws {
    let open = self.making
    let record = try await account.api.makePitch(making)
    // CANCEL pressed while the api answered: the card is gone, so nothing is joined
    // (the pitch stays the maker's, in their pitches)
    guard let open, self.making === open, screen == .makePitch else { return }
    guard let link = PitchLink(record.code) else { throw PitchError("make-failed") }
    // the scene this maker picks first next time
    OnlinePitch.keepScene(making.scene)
    self.making = nil
    enter(
      link, create: true, made: PitchMade(record: record, making: making),
      madePin: making.quick ? nil : making.pin)
  }
}

/// The card's choices while it is open (kept on the model, so a sign-in in the middle
/// comes back to them).
@Observable @MainActor final class MakingState {
  var scene: String
  var mode: PitchVisibility = .invite
  var pin = ""
  var point: PitchPoint?
  /// (3.0, `social.typedNames`) a lasting pitch's typed name: empty is none.
  var typed: TypedNameModel?
  init(scene: String) { self.scene = scene }
}

struct MakePitchCard: View {
  @Bindable var model: GameModel
  let state: MakingState
  @State private var said = ""
  @State private var whereSaid = ""
  @State private var busy = false
  @State private var search = ""
  @State private var found: [AccountCity] = []
  @State private var town: AccountCity?
  @State private var searching: Task<Void, Never>?
  @FocusState private var typingPin: Bool

  private var signedIn: Bool { model.account.signedIn }
  private var quick: Bool { !signedIn }
  // the newest engine's, never the solo session's (a kept 1.13 match runs on the older)
  private var engine: Engine? { GameModel.newestEngine }
  private var sceneRow: MatchOption? {
    GameModel.newestOptions?.cardRows([:]).first { $0.id == "scene" }
  }

  var body: some View {
    CardScreen(width: 520) {
      VStack(alignment: .leading, spacing: 12) {
        Text(MakeWords.kicker).labelStyle()
        Text(MakeWords.title).cardTitle()
        Text(MakeWords.lead).helperText()
        Rule()
        sceneStep
        Rule()
        if quick { quickStep } else { lastingSteps }
        if !said.isEmpty {
          Text(said).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("make-pitch-said")
        }
      }
    } buttons: {
      ButtonRow {
        QuietButton(MakeWords.cancel) { model.cancelMaking() }
          .accessibilityIdentifier("make-pitch-cancel")
      } trailing: {
        Button(action: make) {
          Text(busy ? MakeWords.making : MakeWords.make).frame(minWidth: 160)
        }
        .buttonStyle(WoodButton(accent: true))
        .disabled(busy || (state.mode == .nearby && quick))
        .accessibilityIdentifier("make-pitch-go")
      }
    }
    .onAppear { readyTyped() }
  }

  // MARK: - The scene and its name

  @ViewBuilder private var sceneStep: some View {
    Text(MakeWords.scene).labelStyle().accessibilityAddTraits(.isHeader)
    if let row = sceneRow, let scenery = model.offline?.scene.scenery {
      let value = Binding(
        get: { state.scene },
        set: { v in
          guard v != state.scene else { return }
          state.scene = v
        })
      ForEach(SceneWords.groups, id: \.id) { g in
        let mine = row.scenes(in: g.id)
        if !mine.choices.isEmpty {
          Text(g.word).labelStyle().foregroundStyle(Color.woodInk).accessibilityAddTraits(.isHeader)
          SceneTiles(scenery: scenery, row: mine, value: value, columns: 3)
            .accessibilityIdentifier("make-pitch-scene-\(g.id)")
        }
      }
      let name = row.choices.first { $0.first == state.scene }?.last ?? state.scene
      Text(SceneWords.line(state.scene, name))
        .font(bodyFont(15, relativeTo: .body)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
    }
    // the name: typed, or none (a lasting pitch only, while typing is on)
    if !quick, let typed = state.typed {
      Rule()
      (Text(MakeWords.name) + Text(" " + PinWords.optional).foregroundStyle(Color.woodMuted))
        .labelStyle()
        .accessibilityHidden(true)
      TypedNameField(model: typed, label: MakeWords.name, id: "make-pitch-name-typed", focusFirst: false)
      Text(MakeWords.nameNote).helperText().accessibilityIdentifier("make-pitch-name-note")
    }
  }

  private func readyTyped() {
    guard state.typed == nil, model.socialOn(.typedNames), let names = model.offline?.names else { return }
    state.typed = TypedNameModel(names: names, kind: .pitch)
  }

  // MARK: - A guest's Quick Pitch

  @ViewBuilder private var quickStep: some View {
    Text(MakeWords.quick).labelStyle().accessibilityAddTraits(.isHeader)
    Text(MakeWords.quickNote).helperText()
    Button(MakeWords.signIn) {
      said = ""
      Task { @MainActor in
        if await !model.signIn() { said = MakeWords.notSignedIn }
      }
    }
    .buttonStyle(WoodButton())
    .disabled(busy)
    .accessibilityIdentifier("make-pitch-sign-in")
  }

  // MARK: - A lasting pitch: who can find it, where, its PIN

  @ViewBuilder private var lastingSteps: some View {
    FormRow(MakeWords.mode) { full in
      Segmented(
        label: MakeWords.mode, choices: PitchVisibility.allCases.map { ($0, $0.words) },
        value: Binding(
          get: { state.mode },
          set: {
            state.mode = $0
            said = ""
          }), full: full)
    }
    .accessibilityIdentifier("make-pitch-mode")
    Text(state.mode.note).helperText()
    if state.mode == .nearby { placeStep }
    Rule()
    (Text(MakeWords.pin) + Text(" " + PinWords.optional).foregroundStyle(Color.woodMuted))
      .labelStyle()
      .accessibilityLabel(gameText("\(MakeWords.pin), optional"))
    TextField(PinWords.none, text: Binding(get: { state.pin }, set: { state.pin = $0 }),
      prompt: Text(PinWords.noPin).foregroundStyle(Color.woodMuted))
      .keyboardType(.numberPad).autocorrectionDisabled()
      .font(displayFont(30, relativeTo: .title))
      .multilineTextAlignment(.center)
      .focused($typingPin)
      .padding(.horizontal, 10)
      .frame(maxWidth: 180, minHeight: TW.touch)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .accessibilityLabel(MakeWords.pin)
      .accessibilityIdentifier("make-pitch-pin")
      .onChange(of: state.pin) { _, text in
        // numbers only, four at most (the web's input filter)
        let kept = String(text.filter(\.isASCII).filter(\.isNumber).prefix(4))
        if kept != text { state.pin = kept }
      }
    Text(MakeWords.pinNote).helperText()
  }

  @ViewBuilder private var placeStep: some View {
    Text(PlaceWords.whereLabel).labelStyle()
    Button(PlaceWords.useHere) { useHere() }.buttonStyle(WoodButton()).disabled(busy)
      .accessibilityIdentifier("make-pitch-here")
    if !whereSaid.isEmpty { Text(whereSaid).helperText() }
    Text(PlaceWords.orTown).labelStyle()
    if let town {
      HStack {
        Text(town.text).font(bodyFont(16, .bold)).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 4)
        Button(gameText("CHANGE")) {
          self.town = nil
          state.point = nil
          search = ""
        }.buttonStyle(WoodButton(side: 10))
      }
    } else {
      TextField(PlaceWords.townPrompt, text: $search)
        .textFieldStyle(.roundedBorder).font(bodyFont(17, relativeTo: .body))
        .textContentType(.addressCity).autocorrectionDisabled()
        .onChange(of: search) { _, text in look(text) }
      ForEach(found) { city in
        Button {
          town = city
          found = []
          state.point = city.point
          whereSaid = ""
        } label: {
          Text(city.text).font(bodyFont(16)).foregroundStyle(Color.woodInk)
            .frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading)
            .padding(.horizontal, 10)
            .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
      }
    }
    Text(PlaceWords.kept).helperText()
  }

  private func useHere() {
    busy = true
    whereSaid = ""
    Task { @MainActor in
      defer { busy = false }
      do {
        state.point = try await DeviceLocation.shared.locate()
        town = nil
        whereSaid = PlaceWords.hereSet
      } catch {
        whereSaid = PlaceWords.of(error)
      }
    }
  }

  /// The town search, asked a moment after typing stops (as the place panel's).
  private func look(_ text: String) {
    searching?.cancel()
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
      } catch {
        said = PlaceWords.of(error)
      }
    }
  }

  // MARK: - MAKE THE PITCH

  private func make() {
    guard !busy else { return }
    said = ""
    typingPin = false
    let pin = quick ? "" : state.pin
    if !pin.isEmpty && !PinWords.isPin(pin) {
      said = MakeWords.badPin
      return
    }
    if state.mode == .nearby && quick {
      said = PlaceWords.visSignIn
      return
    }
    if state.mode == .nearby && state.point == nil {
      said = PlaceWords.byCode["bad-point"] ?? MakeWords.errors["make-failed"]!
      return
    }
    // an empty name is none: the pitch goes by its tag
    let typing = !quick && !(state.typed?.text.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    if typing, let typed = state.typed, !typed.check() { return }
    let making = PitchMaking(
      name: typing ? state.typed?.clean : nil, scene: state.scene, mode: quick ? .invite : state.mode,
      pin: pin.isEmpty ? nil : pin, point: state.mode == .nearby ? state.point : nil, quick: quick)
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.makePitch(making)
      } catch let refusal as NameRefusal {
        // a typed name the api refused: said under the field, with its suggestions
        if typing, let typed = state.typed {
          _ = typed.refused(refusal)
        } else {
          said = refusal.words
        }
      } catch {
        said = MakeWords.said(error)
      }
    }
  }
}
