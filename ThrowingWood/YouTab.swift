import KubbPitch
import KubbRenderer
import SwiftUI

// The You and Badges tabs and Settings over the tabs (3.1; the web's
// src/ui/look/you.jsx, badges.jsx and settings.jsx, the canvas's GYou, GBadges and
// GSettings boards; Jamie, 2026-12-14: "I think the app and design is right finally").
//
// You: the face, the name and the tag with COPY and the king's line on the sky; then on
// the paper the three numbers (games, won, pitches), the badges' strip (the newest coins,
// "4 BADGES", opening the Badges tab), the rows Games and replays, Your pitches and
// Settings and account, and EDIT and SHARE. Badges: "4 of 27" beside the title, the Next
// card, then every badge in a grid (three a row, six wide); a tap opens the badge in a
// centred card. Settings: white sections of rows, each its label, its value and a
// chevron; a row with choices opens a centred card of them (never a sheet from below);
// the account's rows, SIGN OUT, EVERYWHERE and DELETE ACCOUNT end it (`SettingsOver`,
// Settings.swift, with every other device setting).

// MARK: - The parts

/// The web's `.lk-row`: a white row with an ink line, its name and line, and the chevron.
struct LinkRow: View {
  let name: String
  var line: String? = nil
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(name).font(displayFont(20, relativeTo: .title3)).foregroundStyle(Color.woodInk)
            .lineLimit(1).minimumScaleFactor(0.7)
          if let line {
            Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted).lineLimit(1)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Chevron()
      }
      .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 10)
      .frame(maxWidth: .infinity, minHeight: 66)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: 2))
      .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name)
    .accessibilityValue(line ?? "")
    .accessibilityAddTraits(.isButton)
  }
}

/// The web's Lucide chevron: 22 square, its line 2.5 of 24.
struct Chevron: View {
  var size: CGFloat = 22
  var body: some View {
    Path { p in
      p.move(to: CGPoint(x: 9, y: 18))
      p.addLine(to: CGPoint(x: 15, y: 12))
      p.addLine(to: CGPoint(x: 9, y: 6))
    }
    .applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
    .stroke(Color.woodInk, style: StrokeStyle(lineWidth: 2.5 * size / 24, lineCap: .round, lineJoin: .round))
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// A card stands over the page: the shell dims the tab bar under it too (HomeShell).
struct OverCardUp: PreferenceKey {
  static let defaultValue = false
  static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// A card over a page (the web's `Card`): the page dimmed under it, the card in the
/// middle with the round × at its corner; a tap outside closes it. Never a sheet from
/// below.
struct OverCard<Content: View>: View {
  var title: String? = nil
  /// A muted line under the title (the web's Card `sub`).
  var sub: String? = nil
  var id: String = "over-card"
  var width: CGFloat = 420
  /// The round × at the corner; false where what it holds has its own way out.
  var closer = true
  let close: () -> Void
  @ViewBuilder let content: () -> Content

  var body: some View {
    ZStack {
      // past the page it stands on: the bar over the page is dimmed with it
      Color.clear.overlay {
        Color.woodInk.opacity(0.45).contentShape(Rectangle()).onTapGesture(perform: close).padding(-2000)
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
      card
        .frame(maxWidth: width)
        // the × at its corner and the shadow under it, inside what scrolls
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, TW.cardShadow + 1)
        .modifier(FitOrScroll(spills: true))
        .padding(.vertical, 16)
    }
    .transition(.opacity)
    #if targetEnvironment(macCatalyst)
    .modifier(MacLayer(close: close))
    #endif
    .accessibilityAddTraits(.isModal)
    .preference(key: OverCardUp.self, value: true)
  }

  private var card: some View {
    let shape = RoundedRectangle(cornerRadius: 14)
    return VStack(alignment: .leading, spacing: 14) {
      if title != nil || sub != nil {
        VStack(alignment: .leading, spacing: 4) {
          if let title {
            Text(title).cardTitle(32).padding(.trailing, 30).accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("\(id)-title")
          }
          if let sub {
            Text(sub).font(bodyFont(16)).foregroundStyle(Color.woodMuted)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("\(id)-sub")
          }
        }
      }
      content()
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(shape.fill(Color.woodPaper))
    .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(shape.fill(Color.woodInk).offset(x: TW.cardShadow, y: TW.cardShadow))
    .overlay(alignment: .topTrailing) {
      if closer {
        Button(action: close) {
          Image(systemName: "xmark").font(.system(size: 17, weight: .heavy)).foregroundStyle(Color.woodInk)
            .frame(width: 40, height: 40)
            .modifier(InkPlate(shape: Circle()))
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .offset(x: 16, y: -18)
        .accessibilityLabel(gameText("Close"))
        .accessibilityIdentifier("\(id)-close")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(id)
    .accessibilityAction(.escape, close)
  }
}

// MARK: - You

/// The You tab (and your profile pushed where the tab is not, a player with no card yet).
struct YouTab: View {
  @Bindable var model: GameModel
  let wide: Bool
  /// Pushed over the tabs: a round back before the head.
  var back: TabBack? = nil
  @State private var badges: MyBadges?
  @State private var badgesFor: String?
  @State private var pitches: [PitchRecord]?
  @State private var pitchesFor: String?

  var body: some View {
    let account = model.account.account
    // wide, the face and the name head the left column (the web's .lk-you grid)
    let inside = wide && account != nil
    TabPage(
      title: YouTabWords.title, wide: wide, titleID: "you-title", back: back,
      head: inside ? nil : head(account).map { AnyView($0) }, bare: inside
    ) {
      EmptyView()
    } content: {
      ScrollView {
        paper(account)
          .padding(.horizontal, wide ? 26 : 16).padding(.top, inside ? 22 : 14).padding(.bottom, wide ? 32 : 24)
          .frame(maxWidth: wide ? .infinity : PickLayout.width, alignment: .leading)
          .frame(maxWidth: .infinity)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("profile-page")
    .task(id: BadgesRow.Load(model)) {
      let id = model.account.account?.id
      if badgesFor != id { badges = nil }
      badgesFor = id
      do {
        badges = try await BadgesRow.load(model) {
          Task { if model.account.account?.id == id, let b = try? await BadgesRow.load(model) { badges = b } }
        }
      } catch {}
    }
    .task(id: AccountPitches.Load(model)) {
      let id = model.account.account?.id
      if pitchesFor != id { pitches = nil }
      pitchesFor = id
      guard model.socialOn(.pitches), id != nil else { return pitches = nil }
      pitches = await AccountPitches.load(model) {
        Task { if model.account.account?.id == id { pitches = await AccountPitches.load(model) } }
      }
    }
  }

  private var board: BadgeBoard? {
    guard model.badgesShown, let badges, let list = BadgeDefs.current else { return nil }
    return BadgeBoard(list: list, known: badges.known, earned: badges.earned)
  }

  /// The face, the name, the tag and the king's line (the web's `lk-you-head`); nil
  /// signed out, where the page says it is checking.
  private func head(_ account: Account?) -> (some View)? {
    guard let account else { return Optional<AnyView>.none }
    let card = account.card
    let face: CGFloat = wide ? 128 : 88
    let layout = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
    return AnyView(
      layout {
        AvatarPicture(king: card?.king, size: face - 2 * TW.line)
          .frame(width: face, height: face)
          .background(Circle().fill(Color.woodPaper))
          .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
          .background(Circle().fill(Color.woodInk).offset(x: 3, y: 3))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          PopTitle(text: card?.name ?? YouTabWords.title, size: 36)
            .accessibilityIdentifier(card == nil ? "you-title" : "profile-name")
          // the tag, COPY and the king's line on one line, wrapping (the web's .lk-you-tagline)
          FlowRow(spacing: 10) {
            if let tag = account.tag, Tags.read(tag) != nil { TagCopy(tag: tag, id: "account-tag", small: true) }
            if let card {
              let line = YouWords.kingLine(avatar: Art.avatarName(card.king), city: card.city?.line)
              if !line.isEmpty {
                Text(line).font(bodyFont(15, .bold, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
                  .fixedSize(horizontal: false, vertical: true)
                  .accessibilityIdentifier("profile-line")
              }
            }
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("account-card"))
  }

  @ViewBuilder private func paper(_ account: Account?) -> some View {
    if let account {
      let numbers = YouTabWords.numbers(board, pitches: pitches)
      if wide {
        HStack(alignment: .top, spacing: 32) {
          VStack(alignment: .leading, spacing: 16) {
            head(account)
            if account.card == nil { make }
            if let numbers { stats(numbers) }
            if account.card != nil { acts(account) }
          }
          .frame(width: 380)
          VStack(alignment: .leading, spacing: 16) {
            strip
            rows
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 16) {
          if account.card == nil { make }
          if let numbers { stats(numbers) }
          strip
          rows
          if account.card != nil { acts(account) }
        }
      }
    } else {
      Text(model.account.checked ? AccountText.signedOut : AccountText.checking).helperText()
        .accessibilityIdentifier("account-checking")
    }
  }

  /// No card yet: say so, and MAKE YOUR PROFILE.
  private var make: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(AccountText.noCard).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
      Button(AccountText.makeCard) { model.accountSheet = .card(first: false) }
        .buttonStyle(WoodButton(accent: true))
        .accessibilityIdentifier("account-edit")
    }
  }

  private func stats(_ n: YouTabWords.Numbers) -> some View {
    HStack(spacing: 10) {
      stat(n.games, YouTabWords.games, "you-games")
      stat(n.won, YouTabWords.won, "you-won")
      if let p = n.pitches { stat(p, YouTabWords.pitches, "you-pitches") }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("you-stats")
  }

  private func stat(_ n: String, _ word: String, _ id: String) -> some View {
    VStack(spacing: 2) {
      Text(n).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.6)
      Text(word).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
    }
    .padding(.vertical, 10).padding(.horizontal, 6)
    .frame(maxWidth: .infinity)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: 2))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(n) \(word)")
    .accessibilityIdentifier(id)
  }

  /// The newest coins and how many badges, opening the Badges tab (the web's strip).
  @ViewBuilder private var strip: some View {
    if let board {
      let had = board.had
      Button {
        if model.homeTabs.contains(.badges) { model.showTab(.badges) }
      } label: {
        HStack(spacing: 12) {
          HStack(spacing: 4) {
            ForEach(board.newest(wide ? YouTabWords.stripCoins : 4)) { b in
              BadgeCoin(badge: b.id, level: b.level, size: 48, steps: b.steps)
            }
          }
          Spacer(minLength: 0)
          Text(had > 0 ? YouTabWords.badges(had) : YouTabWords.noBadges)
            .font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 66)
        .background(HomeLook.wood, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: 2))
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(had > 0 ? YouTabWords.badges(had) : YouTabWords.noBadges)
      .accessibilityAddTraits(.isButton)
      .accessibilityIdentifier("you-badges")
    }
  }

  private var rows: some View {
    VStack(spacing: 10) {
      LinkRow(name: YouTabWords.gamesRow, line: YouTabWords.gamesLine) { model.push(.games) }
        .accessibilityIdentifier("you-games-row")
      if let pitches {
        LinkRow(name: YouTabWords.pitchesRow, line: YouTabWords.pitchesLine(pitches)) { model.push(.yourPitches) }
          .accessibilityIdentifier("account-pitches")
      }
      LinkRow(name: YouTabWords.settingsRow, line: YouTabWords.settingsLine) { model.openSettings() }
        .accessibilityIdentifier("you-settings-row")
    }
  }

  /// EDIT and SHARE, plain, side by side.
  private func acts(_ account: Account) -> some View {
    HStack(spacing: 12) {
      Button {
        model.accountSheet = .card(first: false)
      } label: {
        Text(YouTabWords.edit).frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton(page: true))
      .accessibilityIdentifier("account-card-edit")
      if let tag = account.tag, let link = Tags.link(tag) {
        ShareLink(item: link) {
          Text(YouTabWords.share).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(page: true))
        .accessibilityIdentifier("profile-share")
      }
    }
  }
}

/// Your profile pushed over the tabs (no You tab: a card not made yet): the You page on
/// the sky with the round back.
struct YouPushed: View {
  @Bindable var model: GameModel
  var body: some View {
    ZStack {
      HomeLook.sky.ignoresSafeArea()
      YouTab(model: model, wide: false, back: TabBack(label: SettingsTabWords.back, id: "you-back") { model.popPage() })
        .ignoresSafeArea(edges: .bottom)
    }
    .toolbar(.hidden, for: .navigationBar)
    .onChange(of: model.account.signedIn) { _, now in
      if !now, model.homePath.last == .profile { model.popPage() }
    }
  }
}

// MARK: - Badges

/// The Badges tab: the Next card, then every badge in a grid; a tap opens the badge.
struct BadgesTab: View {
  let model: GameModel
  let wide: Bool
  @State private var badges: MyBadges?
  @State private var badgesFor: String?
  @State private var shown: String?
  @State private var groups: [ModeBadgeGroup] = []
  @State private var groupsFor: String?

  private var owner: String? { model.badgesShown ? model.account.account?.id : nil }
  private var modeGroups: [ModeBadgeGroup] {
    // none while Home shows Kubb alone, as on the web, but for those already earned
    guard owner != nil, groupsFor == owner else { return [] }
    let shown = !ModeLaunch.choices(access: model.modes, player: model.account.player).isEmpty
    return groups.filter { shown || $0.earned > 0 }
  }

  private var board: BadgeBoard? {
    guard model.badgesShown, let badges, let list = BadgeDefs.current else { return nil }
    return BadgeBoard(list: list, known: badges.known, earned: badges.earned)
  }

  var body: some View {
    let board = board
    TabPage(title: BadgesTabWords.title, wide: wide, titleID: "badges-title") {
      if let board {
        PopTitle(text: BadgesTabWords.count(board.had, of: board.badges.count), size: 26)
          .fixedSize()
          .accessibilityIdentifier("badges-summary")
      }
    } content: {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if let board {
            if let next = board.nextUp().first { NextCard(b: next, wide: wide) }
            if board.had == 0 { Text(BadgeWords.none).helperText() }
            grid(board)
            ForEach(modeGroups) { group in
              HStack {
                Text(group.displayName).font(displayFont(23, relativeTo: .title2))
                Spacer()
                Text(BadgesTabWords.count(group.earned, of: group.badges.count)).font(bodyFont(15))
              }
              .accessibilityElement(children: .combine)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("mode-badges-" + group.id)
              grid(group.badges, id: "mode-badge-list-" + group.id)
            }
          } else {
            Text(EmoteWords.loading).helperText()
          }
        }
        .padding(.horizontal, wide ? 26 : 16).padding(.top, wide ? 2 : 14).padding(.bottom, wide ? 32 : 24)
        .frame(maxWidth: wide ? .infinity : PickLayout.width, alignment: .leading)
        .frame(maxWidth: .infinity)
      }
    }
    .overlay {
      if let id = shown, let b = board?.badge(id) ?? modeGroups.flatMap(\.badges).first(where: { "mode." + $0.id == id }) {
        OverCard(id: "badge-card", width: 440, close: { shown = nil }) {
          BadgeDetail(badge: b)
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("badges-tab")
    .task(id: owner) {
      let selected = owner
      if groupsFor != selected {
        groups = []
        if shown?.hasPrefix("mode.") == true { shown = nil }
      }
      groupsFor = selected
      guard let selected else { return }
      let next = try? await model.account.api.modeBadges()
      guard !Task.isCancelled, owner == selected, groupsFor == selected else { return }
      groups = next ?? []
    }
    .task(id: BadgesRow.Load(model)) {
      let account = model.account.account?.id
      if badgesFor != account { badges = nil }
      badgesFor = account
      do {
        badges = try await BadgesRow.load(model) {
          Task { if model.account.account?.id == account, let b = try? await BadgesRow.load(model) { badges = b } }
        }
      } catch {}
    }
  }

  private func grid(_ board: BadgeBoard) -> some View {
    grid(board.tabOrder(), id: "badges-list")
  }

  private func grid(_ badges: [BoardBadge], id: String) -> some View {
    let columns = Array(repeating: GridItem(.flexible(), spacing: wide ? 12 : 10, alignment: .top), count: wide ? 6 : 3)
    return LazyVGrid(columns: columns, spacing: wide ? 12 : 16) {
      ForEach(badges) { b in tile(b) }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(id)
  }

  private func tile(_ b: BoardBadge) -> some View {
    Button {
      shown = b.modeBadge ? "mode." + b.id : b.id
    } label: {
      VStack(spacing: 4) {
        BadgeCoin(badge: b.id, level: b.level, size: 84, steps: b.steps, faded: true, modeBadge: b.modeBadge)
          .padding(.bottom, 2)
        Text(b.displayName).font(displayFont(17, relativeTo: .headline)).multilineTextAlignment(.center)
          .lineLimit(2).minimumScaleFactor(0.8)
          .fixedSize(horizontal: false, vertical: true)
        Text(BadgeBoard.tileLine(b)).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
          .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
          .fixedSize(horizontal: false, vertical: true)
      }
      .foregroundStyle(Color.woodInk)
      .frame(maxWidth: .infinity)
      .padding(.vertical, wide ? 12 : 0).padding(.horizontal, wide ? 6 : 0)
      .frame(maxHeight: .infinity, alignment: .top)
      .background {
        if wide {
          RoundedRectangle(cornerRadius: 10).fill(b.level > 0 ? Color.white : Color.clear)
          RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk.opacity(b.level > 0 ? 1 : 0.35), lineWidth: 2)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(b.displayName), \(BadgeWords.level(b))")
    .accessibilityValue(BadgeBoard.tileLine(b))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("badges-item-\(b.id)")
  }
}

/// The badge nearest its next level (the web's `NextCard`).
private struct NextCard: View {
  let b: BoardBadge
  let wide: Bool
  var body: some View {
    let p = BadgeBoard.progress(b)
    HStack(spacing: 12) {
      BadgeCoin(badge: b.id, level: b.level, size: 64, steps: b.steps).padding(4)
      VStack(alignment: .leading, spacing: 6) {
        Text(BadgesTabWords.next(b.displayName, BadgeBoard.nextLevel(b)))
          .font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
        if b.steps.count > 1 { GreenBar(pct: p.pct) }
        Text(p.toNext ?? b.detail ?? "").font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, 14).padding(.vertical, 12)
    .frame(maxWidth: wide ? 420 : .infinity, alignment: .leading)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(RoundedRectangle(cornerRadius: 12).fill(Color.woodInk).offset(x: 3, y: 3))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("badges-next")
  }
}

/// The web's `.lk-bar`: grass on paper in an ink line.
struct GreenBar: View {
  let pct: Int
  var body: some View {
    Capsule().fill(Color.woodPaper)
      .overlay(alignment: .leading) {
        GeometryReader { g in
          Rectangle().fill(HomeLook.grass).frame(width: g.size.width * CGFloat(max(0, min(100, pct))) / 100)
        }
      }
      .clipShape(Capsule())
      .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 2))
      .frame(height: 14)
      .accessibilityHidden(true)
  }
}

/// A scene's name for a line, nil for an id this build does not draw.
func sceneWord(_ id: String?) -> String? {
  id.flatMap { SceneWords.info[$0] != nil ? SceneID.entry($0).name : nil }
}
