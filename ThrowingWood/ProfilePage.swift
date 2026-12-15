import KubbPitch
import KubbRenderer
import SwiftUI

// Your profile (the 3.0 polish's Profile board with Settings taken out, Jamie,
// 2026-12-11; the web's src/ui/profile-page.js over you.js `profileTop`, `badgeShelf` and
// `playedMost`): "What players see" with EDIT on the wood band, your face, name, "Camping
// king · Duluth, MN", the tag with COPY and SHARE; your badges newest first with ALL; the
// Chips while they are shown (ChipsPart); the pitches you play on most (3, SEE ALL n pushes Your pitches); then Account: who is signed
// in, the newsletter, SIGN OUT, SIGN OUT EVERYWHERE, DOWNLOAD MY DATA and DELETE ACCOUNT
// (`AccountRows`). A page pushed from your face on Pick a pitch's head; signing out or
// deleting the account pops it.

struct ProfilePage: View {
  @Bindable var model: GameModel
  @State private var busy = false
  /// The api's badges and your pitches, loaded on the page (never on a row that may draw
  /// nothing: 3.0.0 build 696 showed no BADGES row).
  @State private var badges: MyBadges?
  @State private var badgesFor: String?
  @State private var pitches: [PitchRecord] = []
  @State private var open: BadgeOpen?
  /// The api's chips (3.0), loaded the same way.
  @State private var chips: MyChips?
  @State private var chipsFor: String?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        if let account = model.account.account {
          top(account)
          VStack(alignment: .leading, spacing: 22) {
            if account.card != nil {
              badgeShelf
              chipsPart
              emotesPart(account)
              pitchesPart
            }
            VStack(alignment: .leading, spacing: 12) {
              Text(YouWords.account).font(displayFont(24, relativeTo: .title2)).foregroundStyle(Color.woodInk)
                .accessibilityAddTraits(.isHeader)
              AccountRows(model: model, busy: $busy).disabled(busy)
            }
          }
          .padding(.horizontal, 18).padding(.vertical, 16)
        } else {
          VStack(alignment: .leading, spacing: 12) {
            Text(YouWords.profile).cardTitle()
            AccountRows(model: model, busy: $busy).disabled(busy)
          }
          .padding(18)
        }
      }
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .navigationTitle(YouWords.profile)
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("profile-page")
    .onChange(of: model.account.signedIn) { _, now in
      if !now, model.homePath.last == .profile { model.popPage() }
    }
    .task(id: BadgesRow.Load(model)) {
      // a failure keeps what was shown for this account; signed out, badges off or
      // another account clears it
      let account = model.account.account?.id
      if badgesFor != account { badges = nil }
      badgesFor = account
      do {
        badges = try await BadgesRow.load(model) {
          Task { if model.account.account?.id == account, let b = try? await BadgesRow.load(model) { badges = b } }
        }
      } catch {}
    }
    .task(id: ChipsLoad(model)) {
      let account = model.account.account?.id
      if chipsFor != account { chips = nil }
      chipsFor = account
      do {
        chips = try await Self.loadChips(model) {
          Task {
            if model.account.account?.id == account, let c = try? await Self.loadChips(model) {
              chips = c
              model.noteEmotesPreview(c)
            }
          }
        }
        // the chips answer says whether this account sees emotes before the switch
        if let chips { model.noteEmotesPreview(chips) }
      } catch {}
    }
    .task(id: AccountPitches.Load(model)) {
      pitches = await AccountPitches.load(model) { Task { pitches = await AccountPitches.load(model) } }
    }
    .fullScreenCover(item: $open) { o in
      if let board { BadgesSheet(board: board, start: o.start) { open = nil } }
    }
  }

  private struct BadgeOpen: Identifiable {
    let start: String?
    var id: String { start ?? "all" }
  }

  // MARK: the top

  private func top(_ account: Account) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(YouWords.whatPlayersSee).labelStyle()
        Spacer()
        QuietButton(account.card == nil ? AccountText.makeCard : YouWords.edit) {
          model.accountSheet = .card(first: false)
        }
        .accessibilityIdentifier("account-edit")
      }
      if let card = account.card {
        HStack(spacing: 14) {
          AvatarPicture(king: card.king, size: 76).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(card.name).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.6)
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("profile-name")
            let line = YouWords.kingLine(avatar: Art.avatarName(card.king), city: card.city?.text)
            if !line.isEmpty {
              Text(line).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
                .accessibilityIdentifier("profile-line")
            }
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account-card")
      } else {
        Text(AccountText.noCard).helperText()
      }
      if let tag = account.tag, Tags.read(tag) != nil {
        HStack {
          TagCopy(tag: tag, id: "account-tag")
          Spacer(minLength: 8)
          if let link = Tags.link(tag) {
            ShareLink(item: link) {
              Text(YouWords.share).font(displayFont(16, relativeTo: .callout)).underline()
                .foregroundStyle(Color.woodInk)
                .frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
            }
            .accessibilityIdentifier("profile-share")
          }
        }
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.woodHeader)
    .overlay(alignment: .bottom) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
  }

  // MARK: badges and pitches

  private var board: BadgeBoard? {
    guard model.badgesShown, let badges, let list = BadgeDefs.current else { return nil }
    return BadgeBoard(list: list, known: badges.known, earned: badges.earned)
  }

  @ViewBuilder private var badgeShelf: some View {
    if let board {
      BadgeShelf(board: board, own: true) { open = BadgeOpen(start: $0) }
    }
  }

  /// Chips under the shelf, while `social.chips` is on or the api's answer says `preview`.
  @ViewBuilder private var chipsPart: some View {
    if model.chipsAsked, let chips, chips.shown(switchOn: model.socialOn(.chips)) {
      ChipsPart(chips: chips)
    }
  }

  /// The emotes' shop row and your three most used, under Chips, while emotes are shown
  /// (the web's profile: chips in, and the switch or the account's preview).
  @ViewBuilder private func emotesPart(_ account: Account) -> some View {
    if model.socialOn(.pitches), model.socialOn(.accounts), let chips,
      model.socialOn(.emotes) || chips.preview
    {
      VStack(alignment: .leading, spacing: 22) {
        EmoteShopRow(model: model)
        MostUsedSection(list: account.emotes)
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("account-emotes")
    }
  }

  /// What the chips' load depends on: the account, and whether badges are on.
  private struct ChipsLoad: Equatable {
    let account: String?
    let on: Bool
    @MainActor init(_ model: GameModel) {
      account = model.account.account?.id
      on = model.chipsAsked
    }
  }

  /// The api's chips: nil signed out or while badges are off; a failure throws and the
  /// page keeps what it showed.
  @MainActor private static func loadChips(
    _ model: GameModel, onFresh: (@MainActor () -> Void)? = nil
  ) async throws -> MyChips? {
    guard model.chipsAsked, model.account.account != nil else { return nil }
    #if targetEnvironment(simulator)
      if let review = ChipsReview.mine() { return review }
    #endif
    return try await ChipsCalls(send: model.account.api.keptSend(onFresh: onFresh)).mine()
  }

  @ViewBuilder private var pitchesPart: some View {
    if model.socialOn(.pitches) {
      let top = YouWords.playedMost(pitches)
      VStack(alignment: .leading, spacing: 4) {
        SectionHead(YouWords.pitches, right: pitches.isEmpty ? nil : String(pitches.count))
        if top.isEmpty {
          Text(YouWords.noPitchesOwn).helperText().accessibilityIdentifier("profile-no-pitches")
        } else {
          ForEach(Array(top.enumerated()), id: \.element.code) { n, p in
            Button {
              model.push(.pitch(p.code))
            } label: {
              YouPitchRow(
                model: model, scene: p.scene, name: p.name, tag: p.tag,
                line: YouWords.profileLine(p, sceneName: sceneWord(p.scene)), note: YouWords.profileNote(p))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile-pitch")
            .hairlineRow(last: n == top.count - 1)
          }
          if pitches.count > top.count {
            Button(YouWords.seeAll(pitches.count)) { model.push(.yourPitches) }
              .buttonStyle(WoodButton())
              .frame(maxWidth: .infinity)
              .padding(.top, 8)
              .accessibilityIdentifier("profile-see-all")
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("account-pitches")
    }
  }
}

/// A scene's name for a line, nil for an id this build does not draw.
func sceneWord(_ id: String?) -> String? {
  id.flatMap { SceneWords.info[$0] != nil ? SceneID.entry($0).name : nil }
}
