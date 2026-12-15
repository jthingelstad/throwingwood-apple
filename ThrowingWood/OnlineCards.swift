import KubbRenderer
import KubbPitch
import SwiftUI

extension GameModel {
  func runOnline(_ body: @escaping @MainActor () async throws -> Void) {
    let owner = online
    Task {
      do { try await body() } catch {
        guard online === owner else { return }
        reportError(error)
        // revision 2: a lobby change mid-match is the host's (the pitch's `not-host` on a
        // `set`), in the web's words
        if let e = error as? PitchError, e.code == "not-host", e.re == "set" {
          self.error = TrustWords.hostOnlyDuringMatch
        } else {
          self.error = "The pitch did not take that. Try again."
        }
      }
    }
  }
  #if targetEnvironment(simulator)
    func beginReview(_ mode: String) {
      switch mode {
      case "entry", "opengames": screen = .onlineEntry
      case "games":
        screen = .home
        homePath = [.games]
      case "join": screen = .join
      // the making card (3.0): a guest's Quick Pitch, or a lasting pitch's (with
      // REVIEW_ACCOUNT), the second with Open, nearby and a PIN typed
      case "make", "makenearby":
        making = MakingState(scene: "beach")
        if mode == "makenearby" {
          making?.mode = .nearby
          making?.pin = "4071"
        }
        makingReturn = .onlineEntry
        screen = .makePitch
      default:
        let env = ProcessInfo.processInfo.environment
        guard let link = PitchLink(env["PITCH_CODE"] ?? "") else {
          screen = .invalidLink
          return
        }
        name = "Brave Birch"
        // an observer: watching a match, between matches, or on an empty pitch
        let observe = ["observe", "observemoved", "watchcard", "noGame"].contains(mode)
        enter(link.observing(observe), create: mode == "host" || mode == "share")
      }
    }
    /// GONE_REVIEW: a dead link with invented pitches and no pitch behind it: `closed`
    /// (anyone, the list), `quick` (yesterday's Quick Pitch) or `mine` (its maker, OPEN
    /// AGAIN).
    func beginGoneReview(_ mode: String) {
      let now = Int(Date().timeIntervalSince1970 * 1000)
      let record = PitchRecord.read(
        try? JSONNode.parse(
          #"{"code":"k7m2q4rstwx3","scene":"beach","name":"Kelp Cove","quick":\#(mode == "quick"),"mine":\#(mode == "mine"),"faded":\#(now)}"#))
      let rows = """
        [{"code":"kc7gr2pmw4xq","scene":"day","name":"Clubhouse Green","players":1,"free":3,"open":true},
         {"code":"rd5stm8rsq2k","scene":"mars","name":"Red Dust Club","players":1,"free":1,"open":true}]
        """
      let page = (try? JSONNode.parse("{\"pitches\":\(rows)}")).map(PitchListPage.read) ?? PitchListPage()
      reviewGone = ReviewGone(closed: mode == "closed", scene: "beach", record: record, rows: page.pitches)
      screen = .pitch
    }
    /// PIN_REVIEW: the card a pitch with a PIN shows someone new, with invented names and
    /// no pitch behind it. `gate`: asked, two numbers typed; `wrong`: four typed and
    /// refused; `wait`: five wrong tries. (`host` is the lobby's row: ONLINE_REVIEW=host.)
    func beginPinReview(_ mode: String) {
      name = "Brave Birch"
      let ask = { (why: PinAsk.Why) in
        PinAsk(why: why, retry: why == .wait ? 600_000 : nil, name: "Frosty Lantern", scene: "snow", host: "Salty Moss")
      }
      let gate = PinGate(ask(.needed))
      switch mode {
      case "wrong", "wait":
        for d in [1, 1, 1, 1] { gate.press(.digit(d)) }
        gate.ask(ask(mode == "wait" ? .wait : .wrong))
      default:
        for d in [4, 0] { gate.press(.digit(d)) }
      }
      reviewPinGate = gate
      screen = .pitch
    }
  #endif
}

struct OnlineCards: View {
  @Bindable var model: GameModel
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    if screen.columns, model.screen == .pitch, let online = model.online, online.stage == .lobby, !online.observing,
      !(model.welcomeCode == online.link.code && !online.isHost)
    {
      // the lobby in two columns (LobbyCard's ColumnsCard), in a window at least 1100 by 600
      LobbyCard(model: model, online: online, columnsButtons: AnyView(buttons))
    } else {
      card
    }
  }

  /// A card with its own BACK is up (a dead link's, GoneCard.swift; the welcome).
  private var goneShown: Bool {
    #if targetEnvironment(simulator)
      if model.reviewGone != nil { return true }
    #endif
    guard model.screen == .pitch, let online = model.online else { return false }
    // the welcome has BACK at its top too (WelcomeCard)
    if online.stage == .lobby, model.welcomeCode == online.link.code, !online.isHost { return true }
    switch online.stage {
    case .faded: return true
    case .notFound: return true
    default: return false
    }
  }

  private var card: some View {
    CardScreen(width: 400) {
     VStack(alignment: .leading, spacing: 12) {
      switch model.screen {
      case .onlineEntry where model.update.blocksOnline:
        // older than the oldest that plays online (versions.json): one card, why and UPDATE
        UpdateOnlineRows()
      case .join:
        JoinCodeRows(model: model)
      case .invalidLink: connection(.notFound)
      default:
        #if targetEnvironment(simulator)
          if let g = model.reviewGone { GoneCard(model: model, code: "k7m2q4rstwx3", closed: g.closed, scene: g.scene) }
        #endif
        if let online = model.online {
          if online.stage == .lobby && online.observing {
            WatchCard(model: model, online: online)
          } else if online.stage == .lobby, model.welcomeCode == online.link.code, !online.isHost {
            WelcomeCard(model: model, online: online)
          } else if online.stage == .lobby {
            LobbyCard(model: model, online: online)
          } else {
            connection(online.stage)
          }
        }
      }
     }
    } buttons: {
      buttons
    }
  }

  /// HOME quiet at the left; the lobby's START, go, at the right for the host.
  private var buttons: some View {
    ButtonRow {
      // Join with a code has its own CANCEL, as the board draws it
      // a dead link has BACK at its top (GoneCard), as the board draws it
      if model.screen != .join, !goneShown {
        // the pitch lobby's BACK (the Lobby board), else HOME
        QuietButton(lobbyShown ? LobbyWords.back : "HOME", action: model.home)
          .accessibilityIdentifier(lobbyShown ? "lobby-home" : "home")
      }
    } trailing: {
      if model.screen == .onlineEntry, model.update.blocksOnline {
        UpdateButton(model: model, accent: true)
      } else if model.screen == .pitch, let online = model.online, online.stage == .lobby,
        VersionWords.asksToUpdate(online.engineLine)
      {
        // this app is the one behind on the pitch, host or not: the way to the newest
        // (START could not start the match anyway: no engine everyone shares)
        UpdateButton(model: model, accent: true)
      } else if model.screen == .pitch, let online = model.online, online.stage == .lobby, !online.observing,
        online.isHost
      {
        LobbyStart(model: model, online: online)
      } else if lobbyShown, let online = model.online {
        // everyone else waits for the host (the Lobby board's foot)
        Text(LobbyWords.waiting(online.members.first(where: \.host)?.name))
          .font(bodyFont(15)).foregroundStyle(Color.woodInk)
          .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("waiting")
      }
    }
  }
  /// The pitch lobby is up (not the welcome, a watcher's card, or a dead link).
  private var lobbyShown: Bool {
    guard model.screen == .pitch, let online = model.online, online.stage == .lobby, !online.observing else { return false }
    return !goneShown
  }

  @ViewBuilder private func connection(_ stage: OnlinePitch.Stage) -> some View {
    switch stage {
    case .notFound where model.online != nil:
      // a pitch the pitch server closed (the Join board, "A dead link")
      if let online = model.online { GoneCard(model: model, code: online.link.code, closed: true, scene: nil) }
    case .notFound:
      // not a pitch's link (the States board): what happened, and the way on
      Text(TrustWords.noPitchTitle).cardTitle()
      Text(TrustWords.noPitch).fixedSize(horizontal: false, vertical: true)
      // JOIN ANOTHER, Join with a code (2.1.2, the web's #342)
      Button(JoinWords.another) { model.openJoinCode() }.buttonStyle(WoodButton(accent: true))
    case .full:
      Text(TrustWords.fullTitle).cardTitle()
      Text(TrustWords.full).fixedSize(horizontal: false, vertical: true)
      // WATCH as the go: a watcher takes a seat when one opens
      if let online = model.online, !online.observing {
        Button("WATCH") { model.enter(online.link.observing(true), create: false) }
          .buttonStyle(WoodButton(accent: true))
      }
    case .unreachable:
      Text("Cannot reach the server").cardTitle()
      Text("Check your connection. The pitch will rejoin when it can.")
    case .replaced:
      Text("Open somewhere else").cardTitle()
      Text("Your place has been opened on another connection.")
    case .kicked:
      Text(TrustWords.kickedTitle).cardTitle()
      Text(TrustWords.kicked)
    case .update:
      // the pitch takes a newer protocol than this build (PROTOCOL.md section 12 item 12):
      // the way to the App Store, and nothing that joins again
      Text(TrustWords.updateTitle).cardTitle()
      Text(TrustWords.update).fixedSize(horizontal: false, vertical: true)
        .onAppear { AppCounter.shared.count(.action(.updateRequiredShown)) }
      UpdateButton(model: model, accent: true)
    case .noGame:
      // an observer's join made the pitch: it has left at once (the web's words, but
      // for where the open games are listed here)
      if let online = model.online { Text("PITCH \(online.link.code)").labelStyle() }
      Text("No game here").cardTitle()
      Text("Nobody is playing on this pitch. Open games are listed on the Play online screen.")
      if let online = model.online {
        Button("JOIN THIS PITCH") { model.enter(online.link.observing(false), create: false) }
          .buttonStyle(WoodButton(accent: true))
      }
    case .sceneUnavailable(let message):
      Text("Cannot show this match").cardTitle()
      Text(message).fixedSize(horizontal: false, vertical: true)
      if let online = model.online, online.isHost && !online.observing {
        Button(TrustWords.newMatch) { model.runOnline { try await online.rematch() } }
          .buttonStyle(WoodButton(accent: true))
      }
    case .faded(_, let scene):
      // 3.0 (PROTOCOL.md 4d): pulled up, or long unplayed (the Join board, "A dead link")
      if let online = model.online { GoneCard(model: model, code: online.link.code, closed: false, scene: scene) }
    case .namesRefused:
      // a match holding a name the game did not make (a forged start): not shown
      if let online = model.online { Text("PITCH \(online.link.code)").labelStyle() }
      Text(NameWords.badMatchTitle).cardTitle()
      Text(NameWords.badMatch).fixedSize(horizontal: false, vertical: true)
    case .outOfStep:
      // engine 1.5.0: an action refused, or a state that could not be checked; nothing
      // more is sent for this match (TrustWords, the web's words): a player waits or leaves,
      // the host may also take the sender off or start a new match
      if let online = model.online {
        Text("PITCH \(online.link.code)").labelStyle()
        Text(TrustWords.title).cardTitle()
        Text(online.outOfStepLine).fixedSize(horizontal: false, vertical: true)
        if online.isHost, !online.observing {
          if let sender = online.outOfStepSender, online.houseLevel == nil {
            Button(TrustWords.takeOff(sender.name)) { online.takeOff(sender.id) }
              .buttonStyle(WoodButton())
          }
          Button(TrustWords.newMatch) { model.runOnline { try await online.rematch() } }
            .buttonStyle(WoodButton(accent: true))
        } else {
          Button(TrustWords.wait) { online.waitOutOfStep() }.buttonStyle(WoodButton(accent: true))
        }
        QuietButton(TrustWords.leave, action: model.home)
      }
    case .reconnecting:
      Text("Reconnecting").cardTitle()
      Text("Rejoining your place on the pitch…")
    default:
      Text("Connecting").cardTitle()
      Text("Joining the pitch…")
    }
  }
}

/// A computer seat's row in the lobby (engine 0.17; the web's lobby.js seatRow and
/// docs/SYSTEM.md "Computer seats"). The host's: under a hairline, the name and
/// " · computer", the level as a segmented bar (Kid, as a word, on a 1.13 Kid pitch a 2.0
/// host made), then up
/// and down in the team's order, across to the other team, and REMOVE quiet at the right.
/// Everyone else's: one line, "Bold Birch · computer · Pro". Either way one group to
/// VoiceOver, "Bold Birch, computer, Pro, 2 of 3 in Team A".
struct SeatRow: View {
  let model: GameModel, online: OnlinePitch, seat: LobbySeat, other: String, otherFull: Bool
  /// A hairline over it, but as its team's first row (the web's `.seat-host`).
  var top = true
  /// The bot's name opens its sheet (the Player board), where names do.
  var open: (() -> Void)? = nil
  var body: some View {
    if online.isHost {
      VStack(alignment: .leading, spacing: 6) {
        if top { Rule() }
        HStack(spacing: 0) {
          face
          name(Text(seat.name).font(bodyFont(16, .bold)))
          Text(SeatWords.computerTag(seat.name)).font(bodyFont(14, .bold)).foregroundStyle(Color.woodMuted)
        }
        .fixedSize(horizontal: false, vertical: true)
        if seat.shownLevel == "kid" || online.houseLevel != nil {
          // a 1.13 Kid pitch's seat, or a house pitch's, whose bots stay at its level
          Text(SeatWords.level(seat.shownLevel)).font(bodyFont(15, .bold)).frame(minHeight: TW.touch)
        } else {
          Segmented(
            label: SeatWords.levelLabel(seat.name),
            choices: SeatWords.seatLevels.map { ($0, SeatWords.level($0)) },
            value: Binding(
              get: { seat.level },
              set: { v in model.runOnline { try await online.seatLevel(seat.id, v) } }))
        }
        HStack(spacing: 8) {
          move("↑", SeatWords.upLabel(seat.name), off: seat.first, .up)
          move("↓", SeatWords.downLabel(seat.name), off: seat.last, .down)
          Button(SeatWords.across(other)) { run(.across(other)) }
            .buttonStyle(WoodButton()).disabled(otherFull)
            .accessibilityLabel(SeatWords.acrossLabel(seat.name, to: other))
          Spacer(minLength: 4)
          QuietButton(SeatWords.remove) { model.runOnline { try await online.removeSeat(seat) } }
            .accessibilityLabel(SeatWords.removeLabel(seat.name))
        }
      }
      .padding(.vertical, 4)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(seat.spoken)
    } else if open != nil {
      // "Bold Birch · bot · Pro" with the name a button
      HStack(spacing: 0) {
        face
        name(Text(seat.name).font(bodyFont(16, .semibold)))
        Text(SeatWords.line(seat.name, seat.shownLevel).dropFirst(seat.name.count)).font(bodyFont(16, .semibold))
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(minHeight: 28, alignment: .leading)
    } else {
      HStack(spacing: 0) {
        face
        Text(SeatWords.line(seat.name, seat.shownLevel)).font(bodyFont(16, .semibold))
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(minHeight: 28, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(seat.spoken)
    }
  }
  /// The bot's level avatar before its name (3.0, web #403), while faces are on.
  @ViewBuilder private var face: some View {
    if let f = online.faceOf(seat.id, level: seat.shownLevel) { FacePicture(face: f, size: 24).padding(.trailing, 6) }
  }
  @ViewBuilder private func name(_ text: Text) -> some View {
    if let open {
      PlayerNameButton(name: seat.name, open: open) { text }
    } else {
      text
    }
  }
  private func move(_ title: String, _ label: String, off: Bool, _ change: SeatWords.Change) -> some View {
    Button { run(change) } label: { Text(title).frame(minWidth: TW.touch - 28) }
      .buttonStyle(WoodButton()).disabled(off)
      .accessibilityLabel(label)
  }
  private func run(_ change: SeatWords.Change) {
    model.runOnline { try await online.moveSeat(seat, change) }
  }
}

/// The Computer row beside computer seats (the web's lobby.js computerRow): "An empty side
/// plays as" with the engine's levels while a side has nobody and no seat. Since engine 2.1
/// there is no "Kid match" switch (Jamie, 2026-12-09: Kid mode is gone from Throwing
/// Wood). A 1.13 pitch a 2.0 host made a Kid match is still shown so, read only (SeatRow,
/// `SeatWords.kidNote`), and plays as its host set it.
struct ComputerRow: View {
  let model: GameModel, online: OnlinePitch, option: MatchOption, form: SeatWords.ComputerRow
  var body: some View {
    let label = SeatWords.label(form)
    let value = online.options["computer"] ?? ""
    FormRow(label) { full in
      if online.isHost {
        Segmented(
          label: label, choices: option.choices.map { ($0[0], $0[1]) },
          value: Binding(get: { value }, set: { v in model.runOnline { try await online.option("computer", v) } }),
          full: full)
      } else {
        // a 1.13 Kid pitch's "kid" is no longer a choice the row lists: its word, read only
        Text(option.choices.first { $0[0] == value }?.last ?? (value == "kid" ? SeatWords.level("kid") : ""))
          .font(bodyFont(15, .bold))
      }
    }
  }
}

/// The host's PLAY, go, in the lobby card's pinned button row.
struct LobbyStart: View {
  let model: GameModel, online: OnlinePitch
  var body: some View {
    Button {
      model.perform { try online.profile(name: model.name) }
      model.runOnline {
        // the start on this host's clock with its UTC offset (MatchClock): every member
        // stamps its actions on it
        try await online.start(seed: Int.random(in: 0..<2_147_483_648), at: MatchClock.start().json)
      }
    } label: {
      Text(LobbyWords.play).frame(minWidth: 110)
    }
    .buttonStyle(WoodButton(accent: true)).disabled(!online.canStart)
  }
}

/// Five or more choices (the system's "Picker": the lobby's Kubbs): a plain button
/// showing the value, which opens the list on a card; the chosen row inverted.
struct ChoiceList: View {
  let label: String
  let choices: [(value: String, text: String)]
  @Binding var value: String
  @State private var open = false
  var body: some View {
    Button {
      open = true
    } label: {
      HStack(spacing: 6) {
        Text(choices.first { $0.value == value }?.text ?? value)
        Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold))
      }
    }
    .buttonStyle(WoodButton())
    .accessibilityLabel(label)
    .accessibilityValue(choices.first { $0.value == value }?.text ?? value)
    .sheet(isPresented: $open) {
      VStack(alignment: .leading, spacing: 8) {
        Text(label).cardTitle(28)
        ForEach(Array(choices.enumerated()), id: \.offset) { i, c in
          let on = c.value == value
          Button {
            value = c.value
            open = false
          } label: {
            Text(c.text).font(bodyFont(17, .bold)).foregroundStyle(on ? Color.woodPaper : Color.woodInk)
              .frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading).padding(.horizontal, 14)
              .background(on ? Color.woodInk : Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
              .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(c.text)
          .accessibilityValue(SegmentWords.value(index: i, count: choices.count, selected: on))
        }
      }
      .padding(TW.cardPadding)
      .frame(maxHeight: .infinity, alignment: .top)
      .presentationDetents([.medium, .large])
      .presentationBackground(Color.woodPaper)
    }
  }
}

struct VersionNotice: View {
  let version: OnlinePitch.VersionCard, watch: () -> Void
  /// UPDATE's action, where the app is the one behind (nil in a review picture).
  var update: (() -> Void)? = nil
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(VersionWords.cardTitle(newer: version == .newer)).cardTitle()
      Text(VersionWords.cardText(newer: version == .newer)).fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 12) {
        Spacer(minLength: 0)
        if version == .newer, let update {
          // this app is the one behind: UPDATE, and WATCH meanwhile
          Button("WATCH", action: watch).buttonStyle(WoodButton())
          Button(UpdateWords.button, action: update).buttonStyle(WoodButton(accent: true))
            .accessibilityHint(UpdateWords.hint)
        } else {
          Button("WATCH", action: watch).buttonStyle(WoodButton(accent: true))
        }
      }
    }.frame(maxWidth: 340).padding(TW.cardPadding).modifier(CardFace()).padding(20)
  }
}

/// The pitch menu (the web's 3.1 menu, as the match menu): BACK TO THE PITCH as go, the
/// plain rows, this match's Raising, HOME quiet (no RESIGN online), the version at the foot.
struct OnlineMenu: View {
  let model: GameModel, online: OnlinePitch
  @Environment(\.dynamicTypeSize) private var type
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let footInRows = FootInRows.at(type, wide: screen.wide)
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text("Menu").cardTitle()
        MenuRows(model: model, feedback: !model.kidMatchShown) { model.screen = .match }
        // this match's own (the menu's Raising); the device's are in Settings
        RaisingSetting(model: model)
        if footInRows { VersionFooter(label: online.board.versionLabel) }
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Spacer()
          QuietButton("HOME", action: model.home)
        }
        if !footInRows { VersionFooter(label: online.board.versionLabel) }
      }
    }
  }
}

/// The card an observer sees between matches, in place of the lobby (the web's
/// src/ui/watching.js, its words): who is on each team, who is watching, and the ways
/// on. No name, no team buttons, no options, no START: it watches. Tonight's score and
/// THIS PITCH'S GAMES (2.1.2), whose REPLAY is the web's replay in a Safari sheet.
struct WatchCard: View {
  let model: GameModel, online: OnlinePitch
  var body: some View {
    let players = online.members.filter { $0.side != nil }
    let host = online.members.first(where: \.host)
    Text("PITCH \(online.link.code)").labelStyle()
    Text("Watching").cardTitle()
    TonightLine(online: online)
    Text(
      players.isEmpty
        ? "Nobody has picked a side yet."
        : host.map { "Waiting for \($0.name) to start the match." } ?? "Waiting for the host to start the match."
    ).font(.subheadline)
    // a row a team, then the watchers, hairlines between them (2.1.2 "Fewer boxes");
    // members by their names and a bot by its own (the web's watching.js, #332)
    ForEach(["A", "B"], id: \.self) { side in
      let names = online.players(side).map { entry in
        switch entry {
        case .member(let m): m.name
        case .seat(let seat): seat.name
        }
      }
      if online.facesOn {
        // (3.0, web #403) each name with its face
        let faced = online.players(side).map { entry in
          switch entry {
          case .member(let m): (id: m.id, name: m.name, face: online.faceOf(m.id))
          case .seat(let seat): (id: seat.id, name: seat.name, face: online.faceOf(seat.id, level: seat.level))
          }
        }
        VStack(alignment: .leading, spacing: 4) {
          Text("Team \(side)").font(.headline)
          if faced.isEmpty { Text("nobody yet") } else { FacedNames(names: faced) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hairlineRow()
      } else {
        (Text("Team \(side)  ").font(.headline) + Text(names.isEmpty ? "nobody yet" : names.joined(separator: ", ")))
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .hairlineRow()
      }
    }
    let watching = online.members.filter { $0.side == nil }
    if online.facesOn {
      VStack(alignment: .leading, spacing: 4) {
        Text("Watching").font(.headline)
        if watching.isEmpty {
          Text(LobbyWords.noneWatching)
        } else {
          FacedNames(names: watching.map { (id: $0.id, name: $0.name + ($0.you ? " (you)" : ""), face: online.faceOf($0.id)) })
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .hairlineRow()
    } else {
      (Text("Watching  ").font(.headline)
        + Text(
          watching.isEmpty
            ? LobbyWords.noneWatching
            : watching.map { $0.name + ($0.you ? " (you)" : "") }.joined(separator: ", ")))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hairlineRow()
    }
    PitchGamesButton(online: online)
    if let reason = online.engineLine, reason != online.note { Text(reason).font(.callout.bold()) }
    if !online.note.isEmpty { Text(online.note).font(.callout.bold()) }
    Button("JOIN THIS PITCH") { model.enter(online.link.observing(false), create: false) }
      .buttonStyle(WoodButton(accent: true))
  }
}

/// The lobby's four hollers between games (the Hollers board's frame 6; the web's
/// lobby.js .lobby-hollers): one tap sends it, and it shows on this player's row.
struct LobbyHollers: View {
  let online: OnlinePitch
  var body: some View {
    // the four in one row, as the board draws them, where each keeps its words on one
    // line; two by two where narrow (a 16e upright), never a word broken over two lines
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 8)], spacing: 8) {
      ForEach(Holler.lobby, id: \.self) { w in
        HollerItemButton(piece: .phrase(w), fill: true) { online.shout(.phrase(w)) }
      }
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(HollerWords.buttonLabel)
    .accessibilityIdentifier("lobby-hollers")
  }
}

/// A lobby holler on its sender's row: display capitals on marigold, an ink line.
struct LobbyHollerTag: View {
  let text: String, name: String
  var body: some View {
    Text(text).font(displayFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodOnGold)
      .lineLimit(1).fixedSize()
      .padding(.horizontal, 6).padding(.vertical, 1)
      .background(Color.woodGold, in: RoundedRectangle(cornerRadius: 4))
      .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
      .transition(.scale(scale: 0.6).combined(with: .opacity))
      .accessibilityLabel("\(name): \(text.capitalized)")
      .accessibilityIdentifier("lobby-holler")
  }
}
