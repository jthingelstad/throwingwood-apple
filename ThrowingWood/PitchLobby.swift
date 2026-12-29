import KubbPitch
import KubbRenderer
import SwiftUI

/// The lobby on a pitch link (3.1, the web's src/ui/lobby.jsx `LobbyScreen`, the canvas's
/// Lobby boards): over the pitch, a round BACK and the pitch menu at the top; the pitch's
/// name and one pill of facts ("Park · Invite only · PIN · #PK7MPQ2R"); a box of seats
/// under Us and Them (your side first), each seat a card with a face, a name and one line,
/// an open spot "Join" or, for the host, "Add"; the box's foot, "This game: …" and, while someone watches,
/// "Watching: …"; the one line over the button, then the host's PLAY or everyone else's
/// READY (shown on their seat; nothing waits on it). Every seat, the menu, the options and
/// who is watching open a centred card (OverCard), never a sheet. Each side shows as many
/// seats as the host's Sides (the options card's first row), and PLAY waits for the open
/// ones on a side someone sits on.
struct LobbyCard: View {
  let model: GameModel, online: OnlinePitch
  @Environment(\.screenGeometry) private var screen

  /// The card over the lobby.
  enum Shown: Equatable {
    case menu, options, watchers, share
    case open(String)
    case seat(String)
  }
  @State private var shown: Shown?
  /// The member the host is asked about taking off this pitch.
  @State private var kicking: PitchMember?
  /// The owner's scene picker is up.
  @State private var picking = false
  /// The pitch's record (API.md "The pitch record"): its mode, PIN, Quick Pitch, owner.
  @State private var record: PitchRecord?
  /// A player's whole profile (VIEW PROFILE), the pitch's card, its games: pages.
  @State private var profile: MemberCard?
  @State private var pitchCard = false

  var body: some View {
    ZStack {
      // the pitch behind is a little darker at the top and the foot (`.lobby-scrim`)
      LinearGradient(
        stops: [
          .init(color: Color.onLightInk.opacity(0.15), location: 0), .init(color: Color.onLightInk.opacity(0), location: 0.4),
          .init(color: Color.onLightInk.opacity(0.2), location: 1),
        ], startPoint: .top, endPoint: .bottom
      ).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
      GeometryReader { geo in
        ScrollView {
          VStack(spacing: low ? 8 : 12) {
            top
            if !low { head }
            box
            Spacer(minLength: 0)
            if !low { foot }
          }
          .padding(.horizontal, 12).padding(.top, low ? 8 : 14).padding(.bottom, low ? 8 : 20)
          .frame(minHeight: low ? nil : geo.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        // with more seats than fit, PLAY stays where it is
        .safeAreaInset(edge: .bottom, spacing: 0) {
          if low { foot.padding(.horizontal, 12).padding(.bottom, 10).accessibilitySortPriority(-1) }
        }
      }
      .accessibilityHidden(shown != nil)
      if let shown { card(shown).zIndex(1) }
    }
    .animation(.easeOut(duration: 0.15), value: shown)
    .fullScreenCover(isPresented: $picking) {
      if let row = sceneRow {
        PickAScene(scenery: online.board.scene.scenery, row: row, value: online.lobbyScene, go: { _ in SceneWords.done }) {
          picked in
          picking = false
          if let picked, picked != online.lobbyScene { Task { await setScene(picked, row: row) } }
        }
      }
    }
    .fullScreenCover(item: Binding(get: { profile.map(ProfileShown.init) }, set: { if $0 == nil { profile = nil } })) { p in
      PlayerPage(model: model, tag: p.card.tag, given: p.card, opensPitches: false) { profile = nil }
        .background(Color.woodPaper)
    }
    .fullScreenCover(isPresented: $pitchCard) {
      PitchCardSheet(model: model, code: online.link.code) {
        pitchCard = false
        Task { await loadRecord() }
      }
    }
    .fullScreenCover(isPresented: Binding(get: { model.gamesOpen }, set: { model.gamesOpen = $0 })) {
      PitchGamesSheet(model: model, online: online, record: record) { model.gamesOpen = false }
    }
    .alert(
      kicking.map { LobbyWords.removeQuestion($0.name) } ?? "",
      isPresented: Binding(get: { kicking != nil }, set: { if !$0 { kicking = nil } })
    ) {
      Button(LobbyWords.remove, role: .destructive) {
        if let m = kicking { online.takeOff(m.id) }
        kicking = nil
      }
      Button(LobbyWords.cancel, role: .cancel) { kicking = nil }
    } message: {
      Text(kicking.map { LobbyWords.removeDetail($0.name) } ?? "")
    }
    // each change the host makes to a seat is said once (SeatWords.says)
    .onChange(of: online.seatNews?.count) {
      if let text = online.seatNews?.text { AccessibilityNotification.Announcement(text).post() }
    }
    .task(id: model.account.signedIn) { await loadRecord() }
    .onAppear(perform: review)
    .onChange(of: model.inviting, initial: true) {
      guard model.inviting else { return }
      model.inviting = false
      shown = .share
    }
    .confirmationDialog(
      gameText("Pick a game"),
      isPresented: Binding(get: { !model.gamesToPick.isEmpty }, set: { if !$0 { model.gamesToPick = [] } }),
      titleVisibility: .visible
    ) {
      ForEach(model.gamesToPick, id: \.self) { id in
        Button(HomeMode(id: id).name) { Task { _ = await model.takeGroup(id) } }
          .accessibilityIdentifier("game-\(id)")
      }
    }
  }

  // MARK: what the screen works from (the web's lobby.js `update`)

  /// The window is at least 1100 by 600 (the web's LTablet): a 760 pt box, two seats a row.
  private var tablet: Bool { screen.columns }
  /// A phone on its side (the web's `max-height: 460px`): the name stands between BACK and
  /// the menu, the note beside PLAY and a seat's face beside its words, so all of it fits.
  private var low: Bool { screen.wide && screen.size.height <= 460 }
  /// The pitches part is on: faces and guests, the profile, the record.
  private var namesOpen: Bool { model.account.isOn && model.socialOn(.pitches) }
  private var you: PitchMember? { online.members.first(where: \.you) }
  private var mySide: String? { you?.side }
  private var words: [String: String] {
    SideWord.of(mySide) { online.teamNames[$0] ?? gameText("Team \($0)") }
  }
  private var house: String? { online.houseLevel }
  private var quick: Bool { house == nil && record?.quick == true }
  private var title: String? { quick ? LobbyWords.quick : online.pitchTitle }
  /// The tag a friend can be told: a lasting pitch's, never a house pitch's.
  private var tellTag: String? { quick || house != nil ? nil : online.pitchTag }
  private var plan: LobbyPlan.Plan {
    LobbyPlan.seats(
      ["A": online.players("A").map(\.id), "B": online.players("B").map(\.id)],
      sides: online.isRace ? 1 : online.sides, unseated: mySide == nil, most: online.seatMax)
  }
  private var people: Int {
    (online.players("A") + online.players("B")).filter { $0.member != nil }.count
  }
  private func room(_ side: String) -> Bool { online.players(side).count < online.seatMax }
  private func other(_ side: String) -> String { side == "A" ? "B" : "A" }
  /// The pitch's card opens from the menu while it has a lasting record.
  private var hasCard: Bool { namesOpen && record != nil && !quick && record?.faded == nil }
  private var sceneRow: MatchOption? {
    online.optionRows.first { $0.id == "scene" }
      ?? model.pitch?.options.cardRows([:]).first { $0.id == "scene" }
  }
  private var mode: PitchVisibility? { house != nil ? nil : (record?.mode ?? (online.isOpen ? .open : .invite)) }
  private var pinShown: Bool { house == nil && !quick && (record?.pin == true || online.pinOn) }
  private var gameLine: String {
    if online.lobbyGame != nil {
      let size = online.isRace ? nil : LobbyWords.gameLine([:], wind: nil, sides: online.sides,
        seated: (mySide == "B" ? ["B", "A"] : ["A", "B"]).map { online.players($0).count })
      return [online.pitch.plays.name, size, online.modeLine].compactMap { $0 }
        .filter { !$0.isEmpty }.joined(separator: " · ")
    }
    let wind = online.optionRows.first { $0.id == "wind" }?.choices.first { $0.first == online.options["wind"] }?.last
    return LobbyWords.gameLine(online.options, wind: wind, sides: online.sides,
      seated: (mySide == "B" ? ["B", "A"] : ["A", "B"]).map { online.players($0).count })
  }
  /// A member is a guest (no card) while the pitches part is on; you are never one
  /// signed in, even before your card reaches the pitch.
  private func guest(_ m: PitchMember) -> Bool {
    namesOpen && m.card == nil && !(m.you && model.account.signedIn)
  }
  private func face(_ m: PitchMember) -> PitchFace { online.faceOf(m.id) ?? .guest }
  private func ring(_ side: String?) -> Color? {
    guard let side else { return nil }
    if online.isRace { return .woodGold } // one list: nobody is on the other side
    return side == (mySide ?? "A") ? .woodGold : Color(skin.teamB)
  }
  private func member(_ id: String) -> PitchMember? { online.members.first { $0.id == id } }
  private func seat(_ id: String) -> LobbySeat? {
    (online.players("A") + online.players("B")).compactMap(\.seat).first { $0.id == id }
  }

  // MARK: the top and the head

  private var top: some View {
    HStack {
      LobbyRound(label: LobbyWords.back, id: "lobby-home", big: tablet, action: model.back) {
        Image(systemName: "chevron.left").font(.system(size: 20, weight: .heavy))
      }
      if low { head.frame(maxWidth: .infinity) } else { Spacer() }
      LobbyRound(label: LobbyWords.menu, id: "lobby-menu", big: tablet, action: { shown = .menu }) {
        VStack(spacing: 4) {
          ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).frame(width: 18, height: 3) }
        }
      }
    }
  }

  private var head: some View {
    let f = LobbyWords.headFacts(
      scene: online.lobbySceneName, mode: mode, pin: pinShown, quick: quick, house: house,
      tag: !quick && online.pitchName != nil ? online.pitchTag : nil)
    let layout = low ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 10))
    return layout {
      if let title {
        PopTitle(text: title, size: tablet ? 48 : low ? 28 : 40)
          .accessibilityIdentifier("lobby-pitch-name")
      }
      HStack(spacing: 0) {
        Text(f.words)
        if f.pin {
          Text(" · ")
          Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)).accessibilityHidden(true)
          Text(" " + LobbyWords.pin)
        }
        if let tag = f.tag {
          Text(" · ")
          Text(tag).accessibilityIdentifier("lobby-pitch-tag")
        }
        if let status = statusText {
          Text(" · " + status).accessibilityIdentifier("lobby-status")
        }
      }
      .font(bodyFont(14, .bold, relativeTo: .subheadline)).foregroundStyle(Color.woodPaper)
      .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
      .padding(.horizontal, 12).padding(.vertical, 4)
      .background(Color.woodInk, in: RoundedRectangle(cornerRadius: 14))
      .accessibilityElement(children: .combine)
      .accessibilityLabel(LobbyWords.headSpoken(f, status: statusText))
      .accessibilityIdentifier("lobby-head-line")
      // FOLLOW (Follow a pitch): someone else's lasting pitch, signed in, never a watcher
      if LobbyFollow.offered(
        signedIn: model.account.account != nil, record: record, house: house != nil, observing: online.observing)
      {
        LobbyFollowToggle(model: model, code: online.link.code)
      }
      if quick, !model.account.signedIn {
        Text(LobbyWords.quickNote).font(bodyFont(14)).foregroundStyle(Color.woodInk)
          .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 12).padding(.vertical, 4)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
          .accessibilityIdentifier("lobby-quick-note")
      }
    }
    .padding(.top, low ? 0 : -6)
  }
  private var statusText: String? {
    switch online.stage {
    case .connecting: gameText("Connecting…")
    case .reconnecting: gameText("Reconnecting…")
    default: nil
    }
  }

  // MARK: the box of seats

  private var box: some View {
    let order = mySide == "B" ? ["B", "A"] : ["A", "B"]
    let shape = RoundedRectangle(cornerRadius: 14)
    return VStack(alignment: .leading, spacing: 10) {
      if online.isRace {
        raceList
      } else {
        HStack(alignment: .top, spacing: 10) {
          ForEach(Array(order.enumerated()), id: \.element) { i, side in
            sideColumn(side, us: i == 0)
          }
        }
      }
      boxFoot
    }
    .padding(12)
    .background(shape.fill(Color.woodPaper))
    .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(shape.fill(Color.woodInk).offset(x: TW.cardShadow, y: TW.cardShadow))
    .frame(maxWidth: tablet ? 760 : .infinity)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("lobby-seats")
  }

  private enum Lane: Identifiable {
    case person(PitchMember), open(String), bot(LobbyFiller)
    var id: String {
      switch self {
      case .person(let m): m.id
      case .open: "open"
      case .bot(let b): "bot-\(b.id)"
      }
    }
  }
  /// A race has one list and no sides: the people as they take their lanes, a place for
  /// whoever has none yet, then the bots that race in the rest.
  private var raceList: some View {
    let side = online.players("B").count < online.players("A").count ? "B" : "A"
    let list = online.racers.map(Lane.person) + (room(side) ? [.open(side)] : []) + online.fillers.map(Lane.bot)
    let across = tablet || low ? 4 : 2
    return Grid(horizontalSpacing: 10, verticalSpacing: 10) {
      ForEach(Array(stride(from: 0, to: list.count, by: across)), id: \.self) { first in
        GridRow {
          ForEach(first..<(first + across), id: \.self) { i in
            if i >= list.count {
              Color.clear.gridCellUnsizedAxes(.vertical)
            } else {
              switch list[i] {
              case .person(let m): takenSeat(m.id, side: m.side ?? side)
              case .open(let side): openSeat(side)
              case .bot(let b): fillerSeat(b)
              }
            }
          }
        }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("lobby-racers")
  }
  /// A bot the race takes along: nobody's to change here (its level is the game's).
  private func fillerSeat(_ b: LobbyFiller) -> some View {
    seatLayout {
      FacePicture(face: .bot(level: b.level), size: 56)
      seatWords(name: SeatWords.seatLabel(b.name), line: LobbyWords.bot)
    }
    .modifier(SeatFace(dashed: false, low: low))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("seat-fill")
  }

  private func sideColumn(_ side: String, us: Bool) -> some View {
    let seats = Array(plan[side].enumerated())
    let across = tablet || (low && seats.count > 1 && screen.size.width >= 740) ? 2 : 1
    return VStack(spacing: 10) {
      Text(words[side] ?? side)
        .font(displayFont(19, relativeTo: .headline))
        .foregroundStyle(us ? Color.woodOnGold : Color.woodPaper)
        .lineLimit(1).truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(us ? Color.woodGold : Color(skin.teamB), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("team-\(side)-word")
      // the seats of a row are one height, the tallest's, as the web's grid makes them
      Grid(horizontalSpacing: 10, verticalSpacing: 10) {
        ForEach(Array(stride(from: 0, to: seats.count, by: across)), id: \.self) { first in
          GridRow {
            ForEach(first..<(first + across), id: \.self) { i in
              if i >= seats.count {
                Color.clear.gridCellUnsizedAxes(.vertical)
              } else if let id = seats[i].element {
                takenSeat(id, side: side)
              } else {
                openSeat(side)
              }
            }
          }
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      if online.kidPitch, online.players(side).contains(where: { $0.seat != nil }) {
        Text(SeatWords.kidNote).helperText()
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("team-\(side)")
  }

  private func openSeat(_ side: String) -> some View {
    let fill = mySide != nil ? LobbyWords.fill : LobbyWords.sit
    // somebody with no place joins at once; the host's opens the card, for its bots and link
    let joins = mySide == nil && !online.isHost && !online.observing && room(side)
    return Button {
      if joins { join(side) } else { shown = .open(side) }
    } label: {
      seatLayout {
        Text("+").font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.onLightInk)
          .frame(width: 44, height: 44)
          .background(Circle().fill(Color.white))
          .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
        Text(fill).font(displayFont(17, relativeTo: .headline)).foregroundStyle(Color.onLightInk)
          .lineLimit(1).minimumScaleFactor(0.7)
      }
      .modifier(SeatFace(dashed: true, low: low))
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(online.isRace ? fill : "\(words[side] ?? side): \(fill)")
    .accessibilityIdentifier("seat-open-\(side)")
  }

  @ViewBuilder private func takenSeat(_ id: String, side: String) -> some View {
    if let s = seat(id) {
      Button { shown = .seat(id) } label: {
        seatLayout {
          FacePicture(face: .bot(level: s.shownLevel), size: 56)
          seatWords(name: SeatWords.seatLabel(s.name), line: LobbyPlan.botLine(named: SeatWords.saysBot(s.name), level: s.level, kid: s.shownLevel == "kid"))
        }
        .modifier(SeatFace(dashed: false, low: low))
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel(s.spoken)
      .accessibilityIdentifier("seat-bot")
    } else if let m = member(id) {
      let line = LobbyPlan.personLine(
        you: m.you, host: m.host, ready: m.ready, away: !m.connected,
        throwLevel: nil, guest: guest(m))
      let tag = you?.throwLevel != nil ? (m.throwLevel ?? ThrowChoice.standard) : nil
      Button { shown = .seat(id) } label: {
        seatLayout {
          RingedFace(face: face(m), size: 56, ring: ring(side))
          VStack(alignment: low ? .leading : .center, spacing: low ? 2 : 4) {
            seatWords(name: m.name, line: line)
            if let tag { SeatThrow(level: tag) }
          }
        }
        .modifier(SeatFace(dashed: false, low: low))
        .opacity(m.connected ? 1 : 0.55)
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel([m.name, line, tag.map(LobbyWords.throwLine) ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
      .accessibilityIdentifier(m.you ? "lobby-you" : "seat-person")
    }
  }

  private var seatLayout: AnyLayout {
    low ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 4))
  }
  private func seatWords(name: String, line: String) -> some View {
    VStack(alignment: low ? .leading : .center, spacing: 2) {
      Text(name).font(displayFont(18, relativeTo: .headline)).foregroundStyle(Color.onLightInk)
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityIdentifier("player-name")
      // an empty line keeps its height, so the seats of a row agree
      Text(line.isEmpty ? " " : line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.onLightMuted)
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityIdentifier("seat-line")
    }
  }

  /// "This game: 2-4-6 · wind off" and, while anyone watches, "Watching: …".
  private var boxFoot: some View {
    let watching = LobbyPlan.watchingLine(online.lobbyWatchers.map { ($0.name, $0.you) })
    // side by side where the box is wide, as the web's
    let layout = tablet || low
      ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
    return layout {
      Button { shown = .options } label: {
        Text("\(LobbyWords.game): \(gameLine)")
          .font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
          .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading).contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityIdentifier("lobby-game-read")
      .overlay { Text(gameLine).hidden().accessibilityIdentifier("lobby-game-line") }
      if let watching {
        Button { shown = .watchers } label: {
          Text("\(LobbyWords.watching): \(watching)")
            .font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: tablet || low ? nil : .infinity, minHeight: TW.touch, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityIdentifier("watchers")
        .overlay { Text(watching).hidden().accessibilityIdentifier("watchers-names") }
      }
    }
  }

  // MARK: the foot: the notes, the one line, PLAY

  private var hint: String? {
    LobbyPlan.hint(
      host: online.isHost, mySide: mySide, hostName: online.members.first(where: \.host)?.name, players: people,
      plan: plan, words: words, emptyBot: online.lobbyGame != nil ? SeatWords.shown("Computer", level: nil) : LobbyWords.botName(online.options["computer"] ?? "club"),
      ready: (online.players("A") + online.players("B")).filter { $0.member?.ready == true }.count,
      race: online.isRace, fillers: !online.fillers.isEmpty)
  }

  private var foot: some View {
    let layout = low ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
    return layout {
      if let line = online.engineLine, line != online.note {
        LobbyNote(text: line, id: "lobby-engine")
      }
      if let newer = online.newerOff { LobbyNote(text: newer, id: "lobby-newer") }
      if !online.note.isEmpty { LobbyNote(text: online.note, id: "lobby-note") }
      if let hint { LobbyNote(text: hint, id: online.isHost ? "lobby-hint" : "waiting") }
      if VersionWords.asksToUpdate(online.engineLine) {
        // this app is the one behind on the pitch, host or not: the way to the newest
        UpdateButton(model: model, accent: true)
      } else if online.isHost {
        Button {
          model.perform { try online.profile(name: model.name) }
          model.runOnline {
            // the start on this host's clock with its UTC offset (MatchClock): every
            // member stamps its actions on it
            try await online.start(seed: Int.random(in: 0..<2_147_483_648), at: MatchClock.start().json)
          }
        } label: {
          Text(LobbyWords.play).frame(maxWidth: .infinity)
        }
        .buttonStyle(PlayStyle(low: low))
        // the open seats on a side someone sits on keep PLAY off (the web's `canPlay`)
        .disabled(!online.canStart || (online.isRace ? people == 0 : plan.open > 0))
        .accessibilityIdentifier("lobby-start")
      } else {
        // everyone else's READY: marigold until pressed, then paper with its tick
        let on = online.readyMe
        Button { online.ready(!on) } label: {
          Text(LobbyWords.readyButton(on: on)).frame(maxWidth: .infinity)
        }
        .buttonStyle(PlayStyle(plain: on, low: low))
        .disabled(mySide == nil || online.stage != .lobby)
        .accessibilityLabel(LobbyWords.ready)
        .accessibilityValue(on ? LobbyWords.isReady : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("lobby-ready")
      }
    }
    .frame(maxWidth: tablet ? 420 : .infinity)
  }

  // MARK: the cards

  @ViewBuilder private func card(_ s: Shown) -> some View {
    let close = { shown = nil }
    switch s {
    case .menu:
      LobbyMenu(
        model: model, online: online,
        title: title ?? LobbyWords.menu,
        sub: [quick ? LobbyWords.quickLine : mode.map(LobbyWords.modeWord), record?.maker.map { LobbyWords.madeBy($0.name) },
          // with no name the title is the tag already
          tellTag == title ? nil : tellTag]
          .compactMap { $0 }.joined(separator: " · "),
        tag: tellTag, gameLine: gameLine, host: online.isHost,
        scene: online.picksScene && (sceneRow?.choices.count ?? 0) > 1 ? online.lobbySceneName : nil,
        pin: pinShown ? (online.isHost ? online.shownPinDigits ?? LobbyWords.pinOn : LobbyWords.pinOn) : nil,
        canDeal: !online.isRace && online.isHost && people >= 2 && !online.players("A").isEmpty && !online.players("B").isEmpty,
        last: online.games.isEmpty ? nil : (online.tonight() ?? LobbyWords.replayLine),
        hasCard: hasCard,
        act: { act in
          shown = nil
          switch act {
          case .share: shown = .share
          case .options: shown = .options
          case .scene: picking = true
          case .deal: break  // dealt by the menu itself
          case .games: model.gamesOpen = true
          case .card: pitchCard = true
          case .other: model.otherGameOpen = true
          }
        }, close: close)
    case .options:
      OverCard(
        title: LobbyWords.optionsTitle,
        sub: online.isHost
          ? LobbyWords.optionsSub : online.members.first(where: \.host).map { LobbyWords.setBy($0.name) },
        id: "lobby-options-sheet", width: 440, close: close
      ) {
        LobbyOptions(model: model, online: online, words: words)
        Button(action: close) { Text(LobbyWords.done).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton(accent: true))
          .accessibilityIdentifier("lobby-options-done")
      }
    case .watchers:
      let list = online.lobbyWatchers
      OverCard(title: LobbyWords.watchingTitle(list.count), id: "watchers-card", width: 440, close: close) {
        VStack(spacing: 8) {
          ForEach(list) { m in
            Button { shown = .seat(m.id) } label: {
              LobbyRowBody(title: m.name, line: m.you ? LobbyWords.you : nil, go: nil) {
                FacePicture(face: face(m), size: 40)
              }
            }
            .buttonStyle(.gamePlain)
            .accessibilityIdentifier("watcher")
          }
        }
      }
    case .share:
      OverCard(id: "share-card", width: 440, closer: false, close: close) {
        SharePitchSheet(model: model, online: online, close: close)
      }
    case .open(let side):
      openCard(side, close: close)
    case .seat(let id):
      if let s = seat(id) {
        botCard(s, close: close)
      } else if let m = member(id) {
        if m.you { youCard(m, close: close) } else { personCard(m, close: close) }
      } else {
        // the seat went (they left, a bot removed): the card closes
        Color.clear.onAppear { shown = nil }
      }
    }
  }

  private func join(_ side: String) {
    model.perform { try online.profile(name: model.name) }
    model.runOnline { try await online.team(side) }
  }

  /// LSeatOpen: JOIN, INVITE BY LINK and the tag, the host's three bots.
  private func openCard(_ side: String, close: @escaping () -> Void) -> some View {
    let sit = !online.observing && room(side) && (online.isRace ? mySide == nil : mySide != side)
    let bots = online.isHost && room(side) && !online.isRace
    return OverCard(title: LobbyWords.fillTitle, sub: online.isRace ? nil : words[side], id: "lobby-seat-open", width: 440, close: close) {
      VStack(spacing: 12) {
        if sit {
          Button {
            close()
            join(side)
          } label: { Text(LobbyWords.sitHere).frame(maxWidth: .infinity) }
            .buttonStyle(WoodButton(accent: true))
            .accessibilityIdentifier("join-\(side)")
        }
        Button { shown = .share } label: { Text(model.account.language.words.invite).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton(accent: !sit, page: sit))
          .accessibilityIdentifier("lobby-invite")
      }
      // only where the tag lets a friend in: an Invite pitch's page has no JOIN
      if let tag = tellTag, mode != .invite {
        Text("\(LobbyWords.tellTag) \(Text(tag).bold())")
          .font(bodyFont(15)).foregroundStyle(Color.woodMuted)
          .accessibilityIdentifier("lobby-tell-tag")
      }
      if bots {
        Text(LobbyWords.orBot).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
        HStack(spacing: 8) {
          // a house pitch's bots are at its level
          ForEach(LobbyWords.botLevels.filter { house == nil || $0.0 == house }, id: \.0) { level, word in
            Button {
              close()
              model.runOnline { try await online.addComputer(side, level: level) }
            } label: {
              Text(word).font(displayFont(18, relativeTo: .headline)).foregroundStyle(Color.onLightInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: TW.touch)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
                .contentShape(Rectangle())
            }
            .buttonStyle(.gamePlain)
            .accessibilityLabel(SeatWords.addLabel(side) + ", " + word)
            .accessibilityIdentifier("add-computer-\(side)-\(level)")
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("add-bot")
      }
    }
  }

  /// LSeatPerson: their profile; for the host MOVE TO the other side and REMOVE.
  private func personCard(_ m: PitchMember, close: @escaping () -> Void) -> some View {
    let g = guest(m)
    let about = m.card.map { PlayerWords.cardLine(avatar: Art.avatarName($0.king), card: $0) }
    let line = [
      about?.isEmpty == false ? about : nil, m.card?.tag,
      g ? LobbyWords.guest : (you?.throwLevel != nil ? LobbyWords.throwLine(m.throwLevel ?? ThrowChoice.standard) : nil),
      m.side.map { online.isRace ? "" : LobbyWords.withSide(words[$0] ?? $0) } ?? LobbyWords.watching,
    ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    let host = online.isHost && house == nil
    return OverCard(id: "lobby-person", width: 440, close: close) {
      WhoHead(face: face(m), name: m.name, line: line, ring: ring(m.side))
      if namesOpen, g {
        Text(LobbyWords.noProfile).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
          .accessibilityIdentifier("lobby-no-profile")
      }
      if namesOpen, !g, let card = m.card {
        Button { profile = card } label: { Text(LobbyWords.profile).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton())
          .accessibilityIdentifier("lobby-view-profile")
      }
      if host, !online.isRace, let side = m.side {
        let to = other(side)
        Button {
          close()
          model.runOnline { try await online.moveMember(m.id, to: to) }
        } label: { Text(LobbyWords.moveTo(words[to] ?? to)).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton())
          .accessibilityIdentifier("member-move")
      }
      if host {
        QuietButton(LobbyWords.remove) {
          close()
          kicking = m
        }
        .accessibilityIdentifier("member-kick")
        .frame(maxWidth: .infinity)
      }
    }
  }

  /// Your own seat: your name (a guest's SETTINGS, where it changes), your throw, the
  /// other side, JUST WATCH.
  private func youCard(_ m: PitchMember, close: @escaping () -> Void) -> some View {
    let side = m.side
    let to = side.map(other)
    let g = namesOpen && model.profileName == nil
    let line = [g ? LobbyWords.guest : nil, side.map { online.isRace ? "" : LobbyWords.withSide(words[$0] ?? $0) } ?? LobbyWords.watching]
      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    return OverCard(id: "lobby-you-card", width: 440, close: close) {
      WhoHead(face: face(m), name: m.name.isEmpty ? model.playedName : m.name, line: line, ring: ring(side), nameID: "lobby-you-name")
      // a guest's name changes only in Settings (YouName's rule)
      if g {
        QuietButton(YouRowWords.settings, action: model.openSettings)
          .accessibilityHint(gameText("Change your name in Settings"))
          .accessibilityIdentifier("you-settings")
      }
      // the person's throw (engine 1.3), where the lobby's engine has one: told to the
      // pitch at once (`me.throw`) and shown on their seat
      if m.throwLevel != nil {
        VStack(alignment: .leading, spacing: 6) {
          Text(LobbyWords.yourThrow).labelStyle().foregroundStyle(Color.woodInk)
          Segmented(
            label: LobbyWords.yourThrow,
            choices: ThrowChoice.choices.map { ($0.id, $0.name) },
            value: Binding(get: { model.throwLevel }, set: { model.throwLevel = $0 }),
            full: true)
            .disabled(online.throwLocked)
          if online.throwLocked {
            Text(LobbyWords.throwLocked).helperText().accessibilityIdentifier("lobby-throw-locked")
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lobby-opt-throw")
      }
      if let to, !online.isRace, room(to) {
        Button {
          close()
          model.runOnline { try await online.team(to) }
        } label: { Text(LobbyWords.moveTo(words[to] ?? to)).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton())
          .accessibilityIdentifier("join-\(to)")
      }
      if side != nil {
        QuietButton(LobbyWords.sitOut) {
          close()
          model.runOnline { try await online.team(nil) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("sit-out")
      }
    }
  }

  /// LSeatBot: how it plays, the host's level, DONE, REMOVE BOT.
  private func botCard(_ s: LobbySeat, close: @escaping () -> Void) -> some View {
    let host = online.isHost && house == nil
    let kid = s.shownLevel == "kid"
    return OverCard(id: "lobby-bot", width: 440, close: close) {
      WhoHead(
        face: .bot(level: s.shownLevel), name: s.name,
        line: kid ? "\(LobbyWords.bot) · \(LobbyWords.levelWord("kid"))" : LobbyWords.botPlays[s.level]?.line ?? "",
        ring: nil)
      if host, !kid {
        VStack(alignment: .leading, spacing: 6) {
          Text(LobbyWords.level).labelStyle().foregroundStyle(Color.woodInk)
          Segmented(
            label: LobbyWords.level, choices: LobbyWords.botLevels.map { ($0.0, $0.1) },
            value: Binding(get: { s.level }, set: { v in model.runOnline { try await online.seatLevel(s.id, v) } }),
            full: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bot-level")
      }
      Button(action: close) { Text(LobbyWords.done).frame(maxWidth: .infinity) }
        .buttonStyle(WoodButton(accent: true))
        .accessibilityIdentifier("bot-done")
      if host {
        QuietButton(LobbyWords.removeBot) {
          close()
          model.runOnline { try await online.removeSeat(s) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("seat-remove")
      }
    }
  }

  // MARK: the record and the scene

  /// The pitch's record for the head (asked while accounts and pitches are on; never for a
  /// house pitch or as an observer).
  private func loadRecord() async {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewing { return }
    #endif
    guard namesOpen, online.houseLevel == nil, !online.observing else { return }
    let got = (try? await model.account.api.pitchRecord(code: online.link.code)) ?? nil
    record = got
  }

  /// The host's Change scene for the game played here; it comes as the pitch's document.
  private func setScene(_ v: String, row: MatchOption) async {
    let name = row.choices.first { $0.first == v }?.last ?? v
    do {
      try await online.playScene(v)
      online.note = PitchCardWords.sceneChanged(name)
    } catch { online.note = PitchCardWords.sceneFailed }
  }

  // MARK: the review pictures (simulator only)

  private var reviewing: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      ProcessInfo.processInfo.environment["LOBBY_REVIEW"] != nil
    #else
      false
    #endif
  }

  private func review() {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      let env = ProcessInfo.processInfo.environment
      if env["SHARE_REVIEW"] != nil { shown = .share }
      if let kind = env["LOBBY_REVIEW"] {
        record = LobbyReview.record
        LobbyReview.seat(online, model: model)
        switch kind {
        case "menu": shown = .menu
        case "options": shown = .options
        case "watchers": shown = .watchers
        case "open": shown = .open("B")
        case "you": shown = .seat(online.pitch.you)
        case "player", "guest", "bot":
          Task {
            // the seats come back from the local pitch first
            try? await Task.sleep(for: .seconds(2))
            if kind == "bot", let seat = online.players("A").compactMap(\.seat).first {
              shown = .seat(seat.id)
            } else {
              shown = .seat(kind == "guest" ? "rv-a3" : "rv-a2")
            }
          }
        default: break
        }
      }
    #endif
  }
}

/// A profile shown whole over the lobby (VIEW PROFILE).
private struct ProfileShown: Identifiable {
  let card: MemberCard
  var id: String { card.tag ?? card.name }
}

/// The pitch menu (LMenu, the web's lobby.jsx `MenuCard`): everything that is not a seat
/// or PLAY, a row each: Share, Options, Change scene (the owner's), PIN, the host's Shuffle
/// teams, Last game, This pitch.
struct LobbyMenu: View {
  enum Act { case share, options, scene, deal, games, card, other }
  let model: GameModel, online: OnlinePitch
  let title: String
  let sub: String
  let tag: String?
  let gameLine: String
  let host: Bool
  /// The scene's name, for its owner; nil: no row.
  let scene: String?
  /// The PIN row's go (the digits for whoever may see them, else ON); nil: no PIN.
  let pin: String?
  /// The host may deal the teams again: two people or more, someone on each side.
  let canDeal: Bool
  /// The Last game row's line; nil: no games yet.
  let last: String?
  let hasCard: Bool
  let act: (Act) -> Void
  let close: () -> Void

  var body: some View {
    OverCard(title: title, sub: sub.isEmpty ? nil : sub, id: "lobby-menu-card", width: 440, close: close) {
      VStack(spacing: 8) {
        row(LobbyWords.share, LobbyWords.shareLine(tag), LobbyWords.shareGo, "share", .share)
        row(LobbyWords.options, LobbyWords.optionsLine(gameLine), host ? LobbyWords.edit : LobbyWords.view, "lobby-options-open", .options)
        if let scene { row(LobbyWords.changeScene, scene, LobbyWords.change, "lobby-scene-change", .scene) }
        if let pin {
          LobbyRowBody(title: LobbyWords.pin, line: LobbyWords.pinLine, go: pin) { EmptyView() }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("lobby-pin")
        }
        if !model.groupGames.isEmpty {
          row(gameText("Play something else"), gameText("Another game, with everyone here"), gameText("PICK"), "lobby-other", .other)
        }
        if canDeal { row(LobbyWords.shuffle, nil, LobbyWords.shuffleGo, "lobby-shuffle", .deal) }
        if let last { row(LobbyWords.lastGame, last, LobbyWords.games.uppercased(), "lobby-games", .games) }
        if hasCard { row(LobbyWords.card, LobbyWords.cardLine, LobbyWords.open, "lobby-pic", .card) }
      }
    }
  }

  private func row(_ title: String, _ line: String?, _ go: String, _ id: String, _ a: Act) -> some View {
    Button {
      if a == .deal { model.runOnline { [online] in try await online.shuffleTeams() } }
      act(a)
    } label: { LobbyRowBody(title: title, line: line, go: go) { EmptyView() } }
      .buttonStyle(.gamePlain)
      .accessibilityIdentifier(id)
  }
}

/// "Play something else": the modes' own card, over the Kubb pitch.
struct GroupGameCard: View {
  let model: GameModel

  var body: some View {
    GroupGamesCard(games: model.groupGames, access: model.modes,
                   staying: { [online = model.online] id in await online?.stayers(to: id) ?? [] },
                   move: { await model.takeGroup($0) }, back: { model.otherGameOpen = false })
  }
}

/// A menu row (the web's `.lb-row`): white, a 2 pt ink line, its title in display type,
/// a muted line under it, the go word at the right.
struct LobbyRowBody<Lead: View>: View {
  let title: String
  let line: String?
  let go: String?
  @ViewBuilder let lead: () -> Lead
  var body: some View {
    HStack(spacing: 10) {
      lead()
      VStack(alignment: .leading, spacing: 1) {
        Text(title).font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.onLightInk)
        if let line {
          Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.onLightMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if let go {
        Text(go).font(bodyFont(15, .bold)).foregroundStyle(Color.onLightMuted).lineLimit(1).fixedSize()
      }
    }
    .foregroundStyle(Color.onLightInk)
    .padding(.horizontal, 14).padding(.vertical, 6)
    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
    .contentShape(Rectangle())
  }
}

/// A seat's card look (the web's GSeat part): 116 pt tall, a 3 pt ink line, white when
/// taken, dashed and see-through when open. Its words are `onLightInk`, as on any white.
private struct SeatFace: ViewModifier {
  let dashed: Bool
  let low: Bool
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: 10)
    return content
      .padding(.horizontal, 6).padding(.vertical, 8)
      .frame(maxWidth: .infinity, minHeight: low ? 76 : 116, maxHeight: .infinity)
      .background(shape.fill(Color.white.opacity(dashed ? 0.55 : 1)))
      .overlay(
        shape.strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: TW.line, dash: dashed ? [8, 5] : [])))
      .contentShape(shape)
  }
}

/// How a seat's player throws, on a line of its own (the web's `.lb-seat-throw`).
private struct SeatThrow: View {
  let level: String
  var body: some View {
    let fill = level == "easy" ? Color(red: 0xDF / 255, green: 0xF3 / 255, blue: 0xD6 / 255)
      : level == "hard" ? Color(red: 0xF8 / 255, green: 0xD9 / 255, blue: 0xD2 / 255) : Color.woodPaper
    Text(LobbyWords.throwLine(level)).font(bodyFont(12, .heavy, relativeTo: .caption))
      .foregroundStyle(level == "easy" || level == "hard" ? Color.onLightInk : Color.woodInk)
      .lineLimit(1).minimumScaleFactor(0.8)
      .padding(.horizontal, 7).padding(.vertical, 1)
      .background(fill, in: Capsule()).overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 1))
  }
}

/// A face with its side's ring (Us marigold, Them violet).
struct RingedFace: View {
  let face: PitchFace
  let size: CGFloat
  let ring: Color?
  var body: some View {
    FacePicture(face: face, size: ring == nil ? size : size - 6)
      .clipShape(Circle())
      .padding(ring == nil ? 0 : 3)
      .overlay { if let ring { Circle().strokeBorder(ring, lineWidth: 3) } }
  }
}

/// A card's head (the web's `WhoHead`): the face at 64, the name in display type, the line.
private struct WhoHead: View {
  let face: PitchFace
  let name: String
  let line: String
  let ring: Color?
  var nameID = "lobby-card-name"
  var body: some View {
    HStack(spacing: 12) {
      RingedFace(face: face, size: 64, ring: ring)
      VStack(alignment: .leading, spacing: 2) {
        Text(name).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
          .lineLimit(2).minimumScaleFactor(0.7)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier(nameID)
        if !line.isEmpty {
          Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("lobby-card-line")
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.trailing, 24)
  }
}

/// The round plate at the lobby's top (the web's `.lk-round`): 48 pt, 52 on a tablet.
private struct LobbyRound<Label: View>: View {
  let label: String
  let id: String
  let big: Bool
  let action: () -> Void
  @ViewBuilder let face: () -> Label
  var body: some View {
    Button(action: action) {
      face().foregroundStyle(Color.woodInk)
        .frame(width: big ? 52 : 48, height: big ? 52 : 48)
        .modifier(InkPlate(shape: Circle()))
        .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(label)
    .accessibilityIdentifier(id)
  }
}

/// A note over PLAY (the web's `.lb-hint`, `.lb-note`): bold, on paper, a 2 pt line.
private struct LobbyNote: View {
  let text: String
  let id: String
  var body: some View {
    Text(text).font(bodyFont(15, .bold)).foregroundStyle(Color.woodInk)
      .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 14).padding(.vertical, 6)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
      .accessibilityAddTraits(.updatesFrequently)
      .accessibilityIdentifier(id)
  }
}

/// PLAY (the web's `.lk-big-xl`): marigold, 68 pt tall, display at 32; while it cannot
/// start, a flat tan with muted words and no shadow.
private struct PlayStyle: GameButtonStyle {
  /// Paper in place of marigold: READY once it is pressed (the web's `lk-big-plain`).
  var plain = false
  /// 56 pt tall on a phone on its side.
  var low = false
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Face(configuration: configuration, plain: plain, low: low)
  }
  private struct Face: View {
    let configuration: ButtonStyleConfiguration
    let plain: Bool
    let low: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 10)
      configuration.label
        .font(displayFont(low ? 28 : 32, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(
          enabled ? (plain ? Color.woodInk : Color.woodOnGold) : Color(red: 0x8A / 255, green: 0x7A / 255, blue: 0x5C / 255)
        )
        .frame(maxWidth: .infinity, minHeight: low ? 56 : 68)
        .background(
          shape.fill(enabled ? (plain ? Color.woodField : Color.woodGold) : Color(red: 0xE3 / 255, green: 0xD7 / 255, blue: 0xBD / 255)))
        .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
        .background(shape.fill(Color.woodInk).offset(x: enabled ? TW.cardShadow : 0, y: enabled ? TW.cardShadow : 0))
        .offset(y: configuration.isPressed && enabled ? 2 : 0)
    }
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The Lobby board's pitch with invented players (LOBBY_REVIEW, simulator only): Kelp
  /// Cove. The people are shown as if they had joined (`reviewLobby`); the bots are the
  /// local pitch server's own seats. Nothing reaches a live server.
  @MainActor enum LobbyReview {
    static let record = PitchRecord.read(
      try? JSONNode.parse(
        ##"{"code":"k7m2q4rstwx3","name":"Kelp Cove","scene":"beach","mode":"nearby","open":true,"pin":true,"##
          + ##""mine":false,"quick":false,"listed":true,"made":1765400000000,"games":27,"regulars":3,"##
          + ##""played":true,"followed":false,"plays":0,"players":[],"tag":"#PK7MPQ2R"}"##))
    private static var seated = false
    static func seat(_ online: OnlinePitch, model: GameModel) {
      let card = { (name: String, king: String) in
        MemberCard(
          name: name, king: king, country: "US", city: "Duluth, MN",
          badges: ["double": BadgeCount(21, 2), "pitchMaker": BadgeCount(3, 2), "winStreak": BadgeCount(3, 1)],
          tag: "#R2DW8KME")
      }
      online.reviewLobby(
        [
          PitchMember(id: "rv-b5", name: "Sunny Pinecone", connected: true, host: false, you: false, side: nil),
          PitchMember(id: "rv-b4", name: "Tom Reyes", connected: true, host: false, you: false, side: nil, card: card("Tom Reyes", "day-king")),
          PitchMember(id: "rv-b3", name: "Lea Moss", connected: true, host: false, you: false, side: nil, card: card("Lea Moss", "snow-king")),
          PitchMember(id: "rv-b2", name: "Ana Quill", connected: true, host: false, you: false, side: "B", throwLevel: "standard", card: card("Ana Quill", "night-king")),
          PitchMember(id: "rv-b1", name: "Jo Berg", connected: true, host: false, you: false, side: "B", throwLevel: "standard", ready: true, card: card("Jo Berg", "beach-king")),
          PitchMember(id: "rv-a4", name: "Sam Ortiz", connected: true, host: false, you: false, side: "A", throwLevel: "standard", card: card("Sam Ortiz", "day-king")),
          PitchMember(id: "rv-a3", name: "Lucky Birch", connected: true, host: false, you: false, side: "A", throwLevel: "easy"),
          PitchMember(id: "rv-a2", name: "Kai Halvorsen", connected: true, host: false, you: false, side: "A", throwLevel: "hard", card: card("Kai Halvorsen", "snow-king")),
        ], name: "Kelp Cove", tag: "#PK7MPQ2R")
      guard !seated, online.isHost else { return }
      seated = true
      model.runOnline {
        try await online.team("A")
        try await online.addComputer("A", level: "club")
        try await online.addComputer("B", level: "pro")
      }
    }
  }
#endif
