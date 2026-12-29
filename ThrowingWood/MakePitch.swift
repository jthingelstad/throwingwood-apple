import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

/// Making a pitch (the web's src/ui/make-pitch.ts and src/net/pitch-making.ts): NEW PITCH
/// opens this card before any join, whatever game is picked on Home. A pitch is where people
/// play, never what (Jamie, 2026-12-27), so it asks for no scene: a name ("optional"),
/// who can find it, and a PIN, asked once and set for good. The api makes it (`POST pitches`)
/// and its code is joined; the game picked on Home is then the first one played there.
/// Making one needs an account (Jamie, 2026-12-27: "hosting requiring an account is a good
/// thing"): a guest is asked to sign in here, and friends still join without one.
/// Nothing is spun (web #408): a pitch goes by the name its maker typed while
/// `social.typedNames` is on, or else by its tag.
extension GameModel {
  /// START A PITCH: the making card where the record makes pitches, else a pitch as before.
  func startPitch(friend: Bool = false) {
    if recordMaking {
      making = MakingState(friend: friend)
      makingReturn = screen
      screen = .makePitch
    } else {
      enter(.fresh(), create: true)
    }
  }

  /// The games of the mode picked on Home, by id: what somebody who just came as host plays.
  var pickedGames: [String] {
    let picked = homeMode.shown(in: HomeModes.list(access: modes, player: account.player)).id
    return ([HomeMode.kubb] + modes.games()).filter { (PitchGame($0)?.variant ?? HomeMode.kubb) == picked }
  }
  /// The new pitch's or the Backyard's host is in its lobby: it plays the mode they came for,
  /// whatever was played there last, and the link is at hand to send. Once, and only while
  /// nobody plays there; anybody else follows the pitch (the web's `pickOnComing`).
  func arrive(_ pitch: OnlinePitch) {
    guard let coming, pitch.pitch.isJoined else { return }
    if pitch.stage == .match || (!pitch.isHost && pitch.members.contains { !$0.you && $0.connected }) {
      self.coming = nil
      return
    }
    guard pitch.stage == .lobby, pitch.mayMove else { return }
    self.coming = nil
    if coming.invite, !pitch.members.contains(where: { !$0.you && $0.connected }) { inviting = true }
    guard let first = coming.games.first else { return }
    if coming.games.count > 1 {
      gamesToPick = coming.games
    } else if first != pitch.pitch.plays.id {
      arriving = true
      Task {
        if let wrong = await takeGroup(first) { notice = wrong }
        arriving = false
        if online === pitch { fillPlace(pitch) }
      }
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
    self.making = nil
    enter(
      link, create: true, made: PitchMade(record: record, making: making),
      madePin: making.pin)
    coming = Coming(games: pickedGames)
  }
}

/// The card's choices while it is open (kept on the model, so a sign-in in the middle
/// comes back to them).
@Observable @MainActor final class MakingState {
  /// PLAY A FRIEND by somebody with no Backyard: a guest hears what signing in gives them.
  let friend: Bool
  var mode: PitchVisibility = .invite
  /// The PIN's bar: Off, or On and four boxes (the web's `pinOn`).
  var pinOn = false
  var pin = ""
  var point: PitchPoint?
  /// (3.0, `social.typedNames`) a lasting pitch's typed name: empty is none.
  var typed: TypedNameModel?
  init(friend: Bool = false) { self.friend = friend }
}

struct MakePitchCard: View {
  @Bindable var model: GameModel
  let state: MakingState
  @State private var said = ""
  /// How many times the name was refused: each one brings the field back into view.
  @State private var nameRefusals = 0
  private static let nameRow = "name"
  @State private var whereSaid = ""
  @State private var busy = false
  @State private var search = ""
  @State private var found: [AccountCity] = []
  @State private var town: AccountCity?
  @State private var searching: Task<Void, Never>?
  @FocusState private var typingPin: Bool

  private var signedIn: Bool { model.account.signedIn }
  // the newest engine's, never the solo session's (a kept 1.13 match runs on the older)
  private var engine: Engine? { GameModel.newestEngine }
  var body: some View {
    ScrollViewReader { rows in
      card.onChange(of: nameRefusals) { withAnimation { rows.scrollTo(Self.nameRow) } }
    }
  }
  private var card: some View {
    CardScreen(width: 520) {
      VStack(alignment: .leading, spacing: 12) {
        if signedIn {
          Text(MakeWords.title).cardTitle()
          Text(MakeWords.lead).helperText()
          nameStep
          Rule()
          lastingSteps
        } else {
          Text(state.friend ? FriendWords.title : MakeWords.title).cardTitle()
          Text(state.friend ? FriendWords.text : MakeWords.guest).helperText()
        }
      }
    } buttons: {
      // what it has to say stays in view: under the rows it was past a sideways phone's edge
      VStack(alignment: .leading, spacing: 12) {
        if !said.isEmpty {
          Text(said).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("make-pitch-said")
        }
        ButtonRow {
          QuietButton(MakeWords.cancel) { model.cancelMaking() }
            .accessibilityIdentifier("make-pitch-cancel")
        } trailing: {
          Button { if signedIn { make() } else { signIn() } } label: {
            Text(!signedIn ? MakeWords.signIn : busy ? MakeWords.making : MakeWords.make).frame(minWidth: 160)
          }
          .buttonStyle(WoodButton(accent: true))
          .disabled(busy)
          .accessibilityIdentifier(signedIn ? "make-pitch-go" : "make-pitch-sign-in")
        }
      }
    }
    .onAppear { readyTyped() }
  }

  // MARK: - Its name

  @ViewBuilder private var nameStep: some View {
    // the name: typed, or none (while typing is on)
    if let typed = state.typed {
      Rule()
      // "NAME (optional)": the label in capitals, the aside as written
      let label = Text(MakeWords.name.uppercased()).font(bodyFont(14, .bold, relativeTo: .subheadline)).tracking(14 * 0.06)
      let aside = Text(" " + MakeWords.skip).font(bodyFont(15, relativeTo: .subheadline))
      Text("\(label)\(aside)")
        .foregroundStyle(Color.woodInk)
        .accessibilityHidden(true)
      // its one note is under the field: what an empty name means, then the check as typed
      TypedNameField(
        model: typed, label: MakeWords.name, id: "make-pitch-name-typed", focusFirst: false,
        placeholder: MakeWords.namePlaceholder)
        .id(Self.nameRow)
    }
  }

  private func readyTyped() {
    guard state.typed == nil, model.socialOn(.typedNames), let names = model.offline?.names else { return }
    state.typed = TypedNameModel(names: names, kind: .pitch, hint: MakeWords.nameNote)
  }

  // MARK: - A guest signs in

  private func signIn() {
    guard !busy else { return }
    said = ""
    busy = true
    Task { @MainActor in
      defer { busy = false }
      guard await model.signIn() else {
        said = MakeWords.notSignedIn
        return
      }
      // they came to play a friend: their Backyard, once they have one, else this card
      guard state.friend, model.making === state else { return }
      await model.loadBackyard()
      if model.ownBackyard != nil, model.making === state { model.inviteToBackyard() }
    }
  }

  // MARK: - Who can find it, where, its PIN

  @ViewBuilder private var lastingSteps: some View {
    Text(MakeWords.mode).labelStyle().foregroundStyle(Color.woodInk).accessibilityAddTraits(.isHeader)
    // Invite, Open, Nearby: one size each across the card (the web's `.make-pitch .seg`)
    Segmented(
      label: MakeWords.mode, choices: PitchVisibility.allCases.map { ($0, MakeWords.modeWords($0)) },
      value: Binding(
        get: { state.mode },
        set: {
          state.mode = $0
          said = ""
        }), full: true
    )
    .accessibilityIdentifier("make-pitch-mode")
    Text(MakeWords.modeNote(state.mode)).helperText().accessibilityIdentifier("make-pitch-mode-note")
    if state.mode == .nearby { placeStep }
    Rule()
    // the PIN: Off or On, then four boxes over one real field
    FormRow(MakeWords.pin) { full in
      Segmented(
        label: MakeWords.pin, choices: [(false, MakeWords.pinOff), (true, MakeWords.pinOn)],
        value: Binding(
          get: { state.pinOn },
          set: {
            state.pinOn = $0
            said = ""
          }), full: full)
    }
    // On puts the keyboard on the boxes once they are there, as the web's does
    .onChange(of: state.pinOn) { _, on in typingPin = on }
    .accessibilityIdentifier("make-pitch-pin-row")
    if state.pinOn {
      MakePinBoxes(pin: Binding(get: { state.pin }, set: { state.pin = $0 }), focused: $typingPin, submit: make)
    }
    Text(MakeWords.pinNote).helperText().accessibilityIdentifier("make-pitch-pin-note")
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
      TextField(PlaceWords.townPrompt, text: $search, prompt: fieldPrompt(PlaceWords.townPrompt))
        .cardField()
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
    // Off sends none; On needs all four numbers
    let pin: String
    switch MakeWords.pin(on: state.pinOn, typed: state.pin) {
    case .none: pin = ""
    case .pin(let four): pin = four
    case .bad:
      said = MakeWords.badPin
      return
    }
    if state.mode == .nearby && state.point == nil {
      said = PlaceWords.byCode["bad-point"] ?? MakeWords.errors["make-failed"]!
      return
    }
    // an empty name is none: the pitch goes by its tag
    let typing = !(state.typed?.text.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    if typing, let typed = state.typed, !typed.check() {
      nameRefusals += 1
      return
    }
    let making = PitchMaking(
      name: typing ? state.typed?.clean : nil, mode: state.mode, pin: pin.isEmpty ? nil : pin,
      point: state.mode == .nearby ? state.point : nil)
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.makePitch(making)
      } catch let refusal as NameRefusal {
        // a typed name the api refused: said under the field, with its suggestions
        if typing, let typed = state.typed {
          _ = typed.refused(refusal)
          nameRefusals += 1
        } else {
          said = refusal.words
        }
      } catch {
        said = MakeWords.said(error)
      }
    }
  }
}

/// Make a pitch's PIN while its bar is On (the web's `.pin-boxes` over one real field):
/// four boxes, a number in each as typed, a marigold ring round the next one while the
/// field has the keyboard. The field itself is clear over them, so a tap anywhere on the boxes
/// brings the number pad; numbers only, four at most. To VoiceOver it is the one field,
/// "PIN to get in".
struct MakePinBoxes: View {
  @Binding var pin: String
  var focused: FocusState<Bool>.Binding
  let submit: () -> Void
  var body: some View {
    let typed = Array(pin)
    HStack(spacing: 10) {
      ForEach(0..<4, id: \.self) { i in
        let next = focused.wrappedValue && i == min(typed.count, 3)
        Text(i < typed.count ? String(typed[i]) : " ")
          .font(displayFont(28, relativeTo: .title))
          .frame(width: 56, height: 56)
          .background(HomeLook.white, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .modifier(PickedRing(on: next, radius: TW.controlRadius, offset: 1))
      }
    }
    .accessibilityHidden(true)
    .overlay {
      TextField("", text: $pin)
        .keyboardType(.numberPad).autocorrectionDisabled().textContentType(.oneTimeCode)
        .focused(focused)
        .foregroundStyle(.clear).tint(.clear)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onSubmit(submit)
        .onChange(of: pin) { _, text in
          // numbers only, four at most (the web's input filter)
          let kept = String(text.filter(\.isASCII).filter(\.isNumber).prefix(4))
          if kept != text { pin = kept }
        }
        .accessibilityLabel(MakeWords.pin)
        .accessibilityValue(PinWords.typed(pin.count))
        .accessibilityIdentifier("make-pitch-pin")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("make-pitch-pin-boxes")
  }
}
