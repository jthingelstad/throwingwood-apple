import KubbPitch
import KubbRenderer
import SwiftUI

/// The name where it is used (`NameRowModel`; 2.1.2, the canvas's Names board, the web's
/// `nameRow`): the name and CHANGE, on the solo card, the lobby (the You row and a side's
/// team name) and the share card. CHANGE opens the picker over the card with the row's
/// label as its title, CANCEL (quiet) and SAVE (go): CANCEL keeps the name, SAVE takes
/// the picked one. The name fits the widest the engine can make (`NameFitTests`); where
/// the name does not fit beside CHANGE (a half-width lobby column), and from the largest
/// three text sizes, CHANGE goes under the name, so no word is broken.
struct NameRowView: View {
  @Bindable var row: NameRowModel
  /// The name's size at the default text size (24 in the lobby, 26 on the solo card).
  var size: CGFloat = 26
  @State private var picking: NamePickerModel?
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    Group {
      if type >= .accessibility3 {
        VStack(alignment: .leading, spacing: 8) { name; change }
      } else {
        // on one line where the whole name fits beside the button; else the button goes
        // under it (a team's name in the lobby's half-width column)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 10) {
            name
            Spacer(minLength: 4)
            change
          }
          VStack(alignment: .leading, spacing: 8) { name; change }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(row.label)
    .onChange(of: row.announcement) { _, said in
      if let said { AccessibilityNotification.Announcement(said).post() }
    }
    #if targetEnvironment(simulator)
      // a review picture of CHANGE's sheet (NAME_REVIEW=change)
      .onAppear {
        if ProcessInfo.processInfo.environment["NAME_REVIEW"] == "change" { picking = row.picker() }
      }
    #endif
    .fullScreenCover(item: $picking) { picker in
      NameChangeSheet(picker: picker, title: row.label) { picked in
        if let picked { row.save(picked) }
        picking = nil
      }
    }
  }

  private var name: some View {
    Text(row.text).font(displayFont(size, relativeTo: .title2)).foregroundStyle(Color.woodInk)
      .lineLimit(type >= .accessibility3 ? nil : 1).minimumScaleFactor(0.6)
      .fixedSize(horizontal: false, vertical: true)
  }

  private var change: some View {
    Button(NamePickerModel.changeWord) { picking = row.picker() }.buttonStyle(WoodButton())
      .lineLimit(1).fixedSize()
      .accessibilityLabel(row.changeLabel)
      .accessibilityIdentifier("name-change")
  }
}

/// CHANGE's sheet (the web's `nameRow` open()): the row's label as the title, the picker,
/// then CANCEL and SAVE.
struct NameChangeSheet: View {
  let picker: NamePickerModel
  let title: String
  /// The picked name on SAVE, nil on CANCEL.
  let close: (String?) -> Void
  var body: some View {
    CardScreen(width: 440) {
      VStack(alignment: .leading, spacing: 12) {
        Text(title).cardTitle()
        NamePickerView(picker: picker, size: 30)
      }
    } buttons: {
      ButtonRow {
        QuietButton(NamePickerModel.cancelWord) { close(nil) }
      } trailing: {
        Button { close(picker.text) } label: { Text(NamePickerModel.saveWord).frame(minWidth: 96) }
          .buttonStyle(WoodButton(accent: true))
          .accessibilityIdentifier("name-save")
      }
    }
    .presentationBackground(.clear)
  }
}

/// The name picker (`NamePickerModel`; the canvas's Names board, option A; the web's
/// `namePicker`), in Settings and the profile as it is and over a card from CHANGE: the
/// name, a button per word with what it is over it (a tap opens that word's sheet), "Tap
/// a word to choose another.", then "Or take one of these", four names, and SHUFFLE
/// THESE under them.
struct NamePickerView: View {
  @Bindable var picker: NamePickerModel
  var size: CGFloat = 30
  @State private var slot: SlotSheet?
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(picker.text).font(displayFont(size, relativeTo: .title2)).foregroundStyle(Color.woodInk)
        .lineLimit(type >= .accessibility3 ? nil : 1).minimumScaleFactor(0.6)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(NamePickerModel.yourName(picker.label, picker.text))
      words
      Text(NamePickerModel.tapWord).helperText()
      Text(NamePickerModel.orTake).labelStyle().foregroundStyle(Color.woodInk).padding(.top, 4)
        .accessibilityHidden(true)
      suggestions
      Button {
        picker.reshuffle()
      } label: {
        Label(NamePickerModel.shuffleWord, systemImage: "shuffle").frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton())
      .accessibilityLabel(picker.shuffleLabel)
      .accessibilityIdentifier("name-shuffle")
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(picker.label)
    .onChange(of: picker.announcement) { _, said in
      if let said { AccessibilityNotification.Announcement(said).post() }
    }
    #if targetEnvironment(simulator)
      // a review picture of a word's sheet (NAME_REVIEW=word: the second word's)
      .onAppear {
        if ProcessInfo.processInfo.environment["NAME_REVIEW"] == "word", picker.slots.count > 1 {
          slot = SlotSheet(slot: 1)
        }
      }
    #endif
    .sheet(item: $slot) { s in
      NameWordSheet(picker: picker, slot: s.slot) { slot = nil }
    }
  }

  private struct SlotSheet: Identifiable {
    let slot: Int
    var id: Int { slot }
  }

  @ViewBuilder private var words: some View {
    let boxes = ForEach(picker.slots) { s in wordBox(s) }
    if type >= .accessibility3 {
      VStack(alignment: .leading, spacing: 10) { prefix; boxes }
    } else {
      HStack(alignment: .bottom, spacing: 10) { prefix; boxes }
    }
  }

  @ViewBuilder private var prefix: some View {
    if let p = picker.prefix {
      Text(p).font(bodyFont(15, .bold, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
        .frame(minHeight: TW.touch)
    }
  }

  private func wordBox(_ s: NamePickerModel.Slot) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(s.what).font(bodyFont(14, .bold, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityHidden(true)
      Button {
        slot = SlotSheet(slot: s.slot)
      } label: {
        HStack(spacing: 4) {
          Text(s.word).font(bodyFont(15, .bold, relativeTo: .subheadline))
            .lineLimit(1).minimumScaleFactor(0.6)
          Spacer(minLength: 0)
          Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold))
        }
        .foregroundStyle(Color.woodPaper)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: TW.touch)
        .background(Color.woodInk, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel(NamePickerModel.chooseWord(s.what, s.word))
      .accessibilityIdentifier("name-word-\(s.slot)")
    }
    .frame(maxWidth: .infinity)
  }

  @ViewBuilder private var suggestions: some View {
    let columns = type >= .accessibility1 ? 1 : 2
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
      ForEach(Array(picker.offered.enumerated()), id: \.element.id) { i, s in
        let on = s.text == picker.text
        Button {
          picker.take(s)
        } label: {
          Text(s.text).font(bodyFont(15, .bold, relativeTo: .subheadline))
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: TW.touch)
            .background(on ? Color.woodInk : Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
            .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(s.text)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("name-suggest-\(i)")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(NamePickerModel.orTake)
  }
}

/// A word's sheet (the web's `openWords`): "Choose a tree" and DONE, "Your name: Brave
/// Birch", then every word that slot can take, grouped by theme with a hairline between
/// groups, the current word ink. A pick changes the name and closes the sheet.
struct NameWordSheet: View {
  let picker: NamePickerModel
  let slot: Int
  let done: () -> Void
  var body: some View {
    let current = picker.parts.words.indices.contains(slot) ? picker.parts.words[slot] : nil
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text(picker.sheetTitle(slot)).cardTitle(28)
        Spacer(minLength: 8)
        QuietButton(NamePickerModel.doneWord, action: done)
      }
      Text(NamePickerModel.yourName(picker.label, picker.text))
        .font(bodyFont(15, relativeTo: .body)).foregroundStyle(Color.woodInk)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          let groups = picker.groups(slot)
          ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
            VStack(alignment: .leading, spacing: 6) {
              Text(g.name).labelStyle().foregroundStyle(Color.woodMuted).accessibilityAddTraits(.isHeader)
              FlowRow(spacing: 6) {
                ForEach(g.words, id: \.self) { w in word(w, on: w == current) }
              }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) { if i > 0 { Rule() } }
          }
        }
      }
    }
    .padding(TW.cardPadding)
    .frame(maxHeight: .infinity, alignment: .top)
    .presentationDetents([.medium, .large])
    .presentationBackground(Color.woodPaper)
  }

  private func word(_ w: String, on: Bool) -> some View {
    Button {
      picker.pick(slot, w)
      done()
    } label: {
      Text(w).font(bodyFont(15, .bold, relativeTo: .subheadline))
        .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(minHeight: TW.touch)
        .background(on ? Color.woodInk : Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(w)
    .accessibilityAddTraits(on ? .isSelected : [])
  }
}

/// The Settings card's words (the web's SETTINGS_TEXT).
enum SettingsWords {
  static var title: String { gameText("Settings") }
  /// Your profile's page title (web 3.0.8: a page of its own, from the face).
  static var profileTitle: String { gameText("Your profile") }
  static var kept: String { gameText("Kept on this device. Game options are in each game's lobby.") }
  /// The device's rows' heading (web 3.0.8, the Settings board).
  static var device: String { gameText("This device") }
  /// A guest's generated name (the Settings board; the web's guestNameRow).
  static var nameForNow: String { gameText("Your name for now") }
  static var shuffle: String { gameText("SHUFFLE") }
  static var nameNote: String { gameText("A name we picked for you. Players see it on the pitch.") }
  /// Under the Throw row (the web's THROW_NOTE).
  static var throwNote: String { gameText("Easy swings slower. Hard has smaller targets.") }
}

/// The words of the You row (the web's SETTINGS_TEXT).
enum YouRowWords {
  /// Under a signed-in player's name, where a guest's would be changed.
  static var fromProfile: String { gameText("From your profile.") }
  /// Under a guest's name where it is shown, not picked (Jamie, 2026-12-10: a guest
  /// changes their name only in Settings).
  static var inSettings: String { gameText("Change your name in Settings.") }
  static var settings: String { gameText("SETTINGS") }
}

/// A name as plain text (never picked here), the line under it, and SETTINGS where a guest
/// changes it.
struct YouName: View {
  let text: String
  let note: String
  var size: CGFloat = 26
  var settings: (() -> Void)?
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if type >= .accessibility3 {
        VStack(alignment: .leading, spacing: 8) { name; button }
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 10) {
            name
            Spacer(minLength: 4)
            button
          }
          VStack(alignment: .leading, spacing: 8) { name; button }
        }
      }
      Text(note).helperText()
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(gameText("Your name"))
  }

  private var name: some View {
    Text(text).font(displayFont(size, relativeTo: .title2)).foregroundStyle(Color.woodInk)
      .lineLimit(type >= .accessibility3 ? nil : 1).minimumScaleFactor(0.6)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("you-name")
  }

  @ViewBuilder private var button: some View {
    if let settings {
      Button(YouRowWords.settings, action: settings).buttonStyle(WoodButton())
        .lineLimit(1).fixedSize()
        .accessibilityHint(gameText("Change your name in Settings"))
        .accessibilityIdentifier("you-settings")
    }
  }
}

/// Settings: the device's own choices in one place (the owner's scopes: name,
/// sound, haptics; and the app's icon), reached from home, a set-up
/// screen's line, the match and pitch menus and the practice menu. Nothing about one game is here: those
/// are the game's options (the solo options, the practice menu, the lobby). The 1.0
/// design: the name picker (2.1.2, the Names board), Sound, Haptics, one muted line,
/// About at the foot (the version is in it) and DONE, go, at the bottom right. The Meter and Meter side
/// rows went with the timed throw, the one throw (the owner, 2026-12-03).
/// App icon follows them: the home screen's icon, a tile per scene's king (the owner's
/// direction, 2026-11-22).
/// Settings over a match or a menu (the card): the device's rows alone. From Pick a pitch
/// it is a page of its own (SettingsOver, YouTab.swift). Your profile is apart from it (web 3.0.8: "your
/// profile and the game settings should be two diff things"), on its own page.
struct SettingsCard: View {
  @Bindable var model: GameModel
  /// Over a mode's game: the way back to its menu, and whether that game holds the throw.
  var done: (() -> Void)?
  var throwLocked = false
  @State private var about = false
  @State private var wrong = false
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 10) {
        Text(SettingsWords.title).cardTitle().accessibilityIdentifier("settings-title")
        DeviceRows(model: model, wrong: { wrong = true }, over: done != nil, held: throwLocked)
        Button(AboutWords.title) { about = true }.buttonStyle(MenuRowStyle())
          .accessibilityIdentifier("settings-about")
      }
      .sheet(isPresented: $about) {
        VStack(alignment: .leading, spacing: 12) {
          Text(AboutWords.title).cardTitle().accessibilityAddTraits(.isHeader)
          ScrollView { AboutRows(model: model).frame(maxWidth: .infinity, alignment: .leading) }
          HStack {
            Spacer()
            QuietButton(gameText("DONE")) { about = false }
          }
        }
        .padding(20)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.woodPaper)
      }
      .sheet(isPresented: $wrong) {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            Text(TranslationReport.title).cardTitle().accessibilityAddTraits(.isHeader)
            TranslationReport(model: model) { wrong = false }
          }
          .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.woodPaper)
      }
    } buttons: {
      ButtonRow {
        EmptyView()
      } trailing: {
        Button {
          if let done { done() } else { model.screen = model.settingsReturn }
        } label: {
          Text(gameText("DONE")).frame(minWidth: 96)
        }
        .buttonStyle(WoodButton(accent: true))
      }
    }
  }
}

/// What About holds, in the page's card and the match card's sheet.
struct AboutRows: View {
  let model: GameModel
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(AboutWords.name).font(displayFont(24, relativeTo: .title2)).foregroundStyle(Color.woodInk)
        .accessibilityIdentifier("about-name")
      if let label = model.pitch?.versionLabel ?? AboutWords.version(app: GameModel.version) {
        VStack(alignment: .leading, spacing: 2) {
          Text(label.text)
          ForEach(label.detail, id: \.self) { Text($0) }
        }
        .font(bodyFont(16)).foregroundStyle(Color.woodMuted)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("about-version")
      }
      ForEach(Array(AboutWords.blocks.enumerated()), id: \.offset) { _, block in row(block) }
    }
  }

  @ViewBuilder private func row(_ block: AboutBlock) -> some View {
    switch block.kind {
    case .heading:
      Text(block.plain).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
        .accessibilityAddTraits(.isHeader)
    case .item:
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(verbatim: "•").foregroundStyle(Color.woodInk).accessibilityHidden(true)
        words(block)
      }
      .font(bodyFont(16))
    case .lede, .text:
      words(block).font(bodyFont(16))
    }
  }

  private func words(_ block: AboutBlock) -> some View {
    Text(block.linked).foregroundStyle(Color.woodInk).tint(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier(block.kind == .lede ? "about-lede" : "about-words")
  }
}

/// Settings' rows (web 3.0.8, the Settings board; the web's settingsCard): the muted line,
/// a guest's "Your name for now" with SHUFFLE (signed in, the name is the profile's), then
/// "This device": Sound, Haptics, Throw and the app icon.
struct DeviceRows: View {
  @Bindable var model: GameModel
  let wrong: () -> Void
  /// Over a mode's game, which may hold the throw.
  var over = false, held = false
  @State private var icon = AppIconChoice()
  @State private var icons = false
  private var locked: Bool { over ? held : model.online?.throwLocked == true }
  var body: some View {
    Text(SettingsWords.kept).helperText().accessibilityIdentifier("settings-kept")
    if model.profileName == nil {
      GuestNameRow(model: model)
      Rule().padding(.top, 4)
    }
    LanguageRow(language: model.account.language, wrong: wrong)
    Text(SettingsWords.device).font(displayFont(24, relativeTo: .title2)).foregroundStyle(Color.woodInk)
      .accessibilityAddTraits(.isHeader).accessibilityIdentifier("settings-heading")
      .padding(.top, 4)
    FeedbackSettings(feedback: model.feedback)
    #if targetEnvironment(macCatalyst)
    if !over { Button(gameText("Controls & timing")) { model.macCommand(.controls) }.buttonStyle(MenuRowStyle()) }
    #endif
    // the throw a person starts each game with (the web's Throw row); a lobby changes it
    // for one game
    ThrowRow(model: model).disabled(locked)
    Text(locked ? LobbyWords.throwLocked : SettingsWords.throwNote).helperText()
    if icon.available {
      // one row, the picker in a short sheet (the Settings board)
      FormRow(gameText("App icon")) { _ in
        Button {
          icons = true
        } label: {
          HStack(spacing: 6) {
            Text(SceneID.entry(icon.icon.scene).name.uppercased())
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
          }
          .frame(minWidth: 120)
        }
        .buttonStyle(WoodButton(side: 10))
        .accessibilityLabel(gameText("App icon, \(SceneID.entry(icon.icon.scene).name)"))
        .accessibilityIdentifier("settings-icon")
      }
      .sheet(isPresented: $icons) {
        VStack(alignment: .leading, spacing: 12) {
          AppIconSettings(choice: icon)
          HStack {
            Spacer()
            QuietButton(gameText("DONE")) { icons = false }
          }
        }
        .padding(20)
        .presentationDetents([.medium])
        .presentationBackground(Color.woodPaper)
      }
    }
  }
}

/// A guest's name on Settings (the Settings board; the web's guestNameRow): the guest
/// face, the name and SHUFFLE, which spins a new one from the engine's words.
struct GuestNameRow: View {
  @Bindable var model: GameModel
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(SettingsWords.nameForNow).font(bodyFont(15, .semibold, relativeTo: .subheadline))
        .foregroundStyle(Color.woodMuted)
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          face
          name
          Spacer(minLength: 8)
          shuffle.fixedSize()
        }
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 10) {
            face
            name
          }
          shuffle
        }
      }
      Text(SettingsWords.nameNote).helperText()
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings-name-row")
  }
  private var face: some View { FacePicture(face: .guest, size: 40).accessibilityHidden(true) }
  private var name: some View {
    Text(model.name).font(displayFont(26, relativeTo: .title2)).foregroundStyle(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("settings-name-text")
  }
  private var shuffle: some View {
    Button(SettingsWords.shuffle) {
      if let names = model.offline?.names, let next = (try? names.roll(.player))?.text, !next.isEmpty {
        model.name = next
      }
    }
    .buttonStyle(WoodButton(side: 10))
    .accessibilityLabel(gameText("Shuffle your name"))
    .accessibilityIdentifier("settings-name-shuffle")
  }
}

/// The way to Settings from a menu card.
struct SettingsButton: View {
  let model: GameModel
  var body: some View {
    Button(action: model.openSettings) {
      Text(gameText("Settings"))
    }
    .accessibilityHint(FeedbackSettings.offersHaptics ? gameText("Your name, sound, haptics and app icon") : "")
  }
}

// MARK: - Settings over the tabs (3.1)

/// Settings over the tabs, from the gear or You's "Settings and account": on the sky with
/// the round back, sections of rows, a centred card of choices for a row, the account's
/// rows and buttons, and About at the foot.
struct SettingsOver: View {
  @Bindable var model: GameModel
  /// Over the tabs on a wide screen (the bar at the top): the page's head as the tabs'.
  var wide = false
  @State private var pick: Pick?
  @State private var icons = false
  @State private var about = false
  @State private var wrong = false
  @State private var icon = AppIconChoice()
  @State private var busy = false
  @State private var said = ""
  @State private var exported: ExportedData?
  @Environment(\.dynamicTypeSize) private var type

  /// A row's choices, open in a card.
  struct Pick: Identifiable {
    let label: String
    let id: String
    let choices: [(value: String, word: String)]
    let value: String
    var note: String? = nil
    let set: (String) -> Void
  }

  var body: some View {
    ZStack {
      // on a wide screen the tab's own picture stays behind the page (HomeShell)
      if !wide { HomeLook.sky.ignoresSafeArea() }
      TabPage(
        title: SettingsTabWords.title, wide: wide, titleID: "settings-title",
        back: TabBack(label: SettingsTabWords.back, id: "settings-back") { model.closeSettingsOver() }
      ) {
        EmptyView()
      } content: {
        ScrollView {
          VStack(spacing: 16) { sections }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .disabled(busy)
      }
    }
    .overlay {
      if let pick {
        OverCard(title: pick.label, id: "\(pick.id)-pick", close: { self.pick = nil }) { choices(pick) }
      } else if icons {
        OverCard(id: "settings-icon-pick", width: 440, close: { icons = false }) { AppIconSettings(choice: icon) }
      } else if about {
        OverCard(title: AboutWords.title, id: "about", close: { about = false }) { AboutRows(model: model) }
      } else if wrong {
        OverCard(title: TranslationReport.title, id: "settings-wrong-card", width: 440, close: { wrong = false }) {
          TranslationReport(model: model) { wrong = false }
        }
      }
    }
    .toolbar(.hidden, for: .navigationBar)
    .sheet(item: $exported) { file in ShareSheet(items: [file.url]) }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings-over")
  }

  @ViewBuilder private var sections: some View {
    if model.profileName == nil { guestName }
    section(SettingsTabWords.device, id: "settings-device") {
      row(onOff(SettingsTabWords.sound, id: "mute", model.feedback.sound) { model.feedback.sound = $0 }, first: true)
      if FeedbackSettings.offersHaptics {
        row(onOff(SettingsTabWords.haptics, id: "haptics", model.feedback.haptics) { model.feedback.haptics = $0 })
      }
      if icon.available {
        SetRow(label: SettingsTabWords.appIcon, value: SceneID.entry(icon.icon.scene).name, id: "settings-icon") {
          icons = true
        }
      }
    }
    #if targetEnvironment(macCatalyst)
    Button(gameText("Controls & timing")) { model.macCommand(.controls) }.buttonStyle(MenuRowStyle())
    #endif
    section(SettingsTabWords.games, id: "settings-games") {
      // locked while a match this device plays on a pitch runs (OnlinePitch.throwLocked)
      let locked = model.online?.throwLocked == true
      row(
        Pick(
          label: SettingsTabWords.throw, id: "menu-throw",
          choices: ThrowChoice.choices.map { ($0.id, $0.name) }, value: model.throwLevel,
          note: SettingsWords.throwNote, set: { model.throwLevel = $0 }), first: true)
        .disabled(locked)
        .accessibilityHint(locked ? LobbyWords.throwLocked : "")
      if locked {
        Text(LobbyWords.throwLocked).helperText()
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 14).padding(.bottom, 10)
          .accessibilityHidden(true)
          .accessibilityIdentifier("menu-throw-locked")
      }
      Rectangle().fill(HomeLook.wood).frame(height: 2)
      LanguageRow(language: model.account.language) { wrong = true }
    }
    if let account = model.account.account { signedIn(account) }
    let line = said.isEmpty ? (model.accountSaid ?? (model.account.endedElsewhere ? AccountWords.endedElsewhere : "")) : said
    AccountStatus(text: line)
    SetRow(label: AboutWords.title, value: "", id: "settings-about", rule: false) { about = true }
      .modifier(SetSection())
    // Apple asks for the policy inside the app (App Review 5.1.1); signed out too
    Link(destination: Self.privacy) {
      Text(gameText("Privacy policy")).font(bodyFont(14, .semibold, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
        .underline().padding(.horizontal, 8).frame(minHeight: TW.touch).contentShape(Rectangle())
    }
    .accessibilityIdentifier("settings-privacy")
  }

  @ViewBuilder private func signedIn(_ account: Account) -> some View {
    section(SettingsTabWords.account, id: "settings-account") {
      SetRow(
        label: SettingsTabWords.signedInAs, value: account.emailDisabled ? (account.recoveryEmail ?? account.tag ?? "") : account.email,
        id: "account-email", chevron: false, rule: false,
        action: nil)
      if model.appleLink || model.appleSignIn || model.socialOn(.accountRecovery) || model.socialOn(.steamPair)
        || !account.manageable(model.socialOn).isEmpty {
        SetRow(label: gameText("Sign-in methods"), value: account.methodsLabel, id: "account-methods") {
          model.accountSheet = .methods(account.id)
        }
      }
      row(
        onOff(SettingsTabWords.newsletter, id: "account-newsletter", account.newsletter) { on in
          run { try await model.account.setNewsletter(on) }
        })
      // (once the api has said whether it is hidden)
      if let backyard = model.ownBackyard {
        row(Pick(
          label: SettingsTabWords.hideBackyard, id: "account-backyard",
          choices: [("on", SettingsTabWords.on), ("off", SettingsTabWords.off)],
          value: backyard.hidden ? "on" : "off", note: SettingsTabWords.hideBackyardNote
        ) { choice in
          run { try await model.hideBackyard(choice == "on") }
        })
      }
      if let on = account.turnNotices {
        row(Pick(
          label: gameText("Turn reminders"), id: "account-turn-notices",
          choices: [("on", SettingsTabWords.on), ("off", SettingsTabWords.off)],
          value: on ? "on" : "off",
          note: gameText("Get a note when it is your turn. This setting applies to all your devices.")
        ) { choice in
          run {
            let enable = choice == "on"
            if enable { await PushAlerts.shared.ask() }
            try await model.account.setTurnNotices(enable, player: account.id)
          }
        })
        if on && PushAlerts.shared.canAsk {
          SetRow(label: gameText("Allow notifications here"), value: "", id: "account-turn-device") {
            Task { await PushAlerts.shared.ask() }
          }
        } else if on && PushAlerts.shared.refused {
          Text(gameText("Allow notifications for Throwing Wood in Settings to get reminders here."))
            .helperText().frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.bottom, 10)
        }
      }
      SetRow(label: SettingsTabWords.download, value: "", id: "account-download") { download() }
    }
    HStack(spacing: 12) {
      Button { signOut() } label: { Text(SettingsTabWords.signOut).frame(maxWidth: .infinity) }
        .buttonStyle(WoodButton(page: true))
        .accessibilityIdentifier("account-signout")
      // asks first (the web's #409)
      Button { model.accountSheet = .confirmSignOutAll } label: {
        Text(SettingsTabWords.everywhere).frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton(page: true))
      .accessibilityLabel(SettingsTabWords.everywhereLabel)
      .accessibilityIdentifier("account-signout-all")
    }
    Button { model.accountSheet = .confirmDelete } label: {
      Text(SettingsTabWords.remove).font(displayFont(18, relativeTo: .headline))
        .foregroundStyle(Self.red).underline(true, color: Self.red)
        .padding(.horizontal, 8).frame(minHeight: TW.touch).contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityIdentifier("account-delete")
  }

  static let privacy = URL(string: "https://throwingwood.com/privacy/")!

  /// DELETE ACCOUNT's red (the web's `.lk-set-delete`).
  static let red = Color(red: 0xA8 / 255, green: 0x32 / 255, blue: 0x1E / 255)

  /// A guest's generated name, with SHUFFLE (the web's GuestName).
  private var guestName: some View {
    VStack(alignment: .leading, spacing: 0) {
      head(SettingsWords.nameForNow)
      HStack(spacing: 10) {
        FacePicture(face: .guest, size: 40).accessibilityHidden(true)
        Text(model.name).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityIdentifier("settings-name-text")
        Button(SettingsWords.shuffle) {
          if let names = model.offline?.names, let next = (try? names.roll(.player))?.text, !next.isEmpty {
            model.name = next
          }
        }
        .buttonStyle(WoodButton(side: 18, page: true)).fixedSize()
        .accessibilityLabel(gameText("Shuffle your name"))
        .accessibilityIdentifier("settings-name-shuffle")
      }
      .padding(.horizontal, 14).padding(.vertical, 8)
      Text(SettingsWords.nameNote).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.bottom, 12)
    }
    .modifier(SetSection())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings-name-row")
  }

  private func section<Rows: View>(_ title: String, id: String, @ViewBuilder rows: () -> Rows) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      head(title)
      VStack(spacing: 0) { rows() }
    }
    .modifier(SetSection())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(id)
  }

  private func head(_ title: String) -> some View {
    Text(title.uppercased()).font(displayFont(19, relativeTo: .headline)).foregroundStyle(Color.woodInk)
      .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 2)
      .accessibilityAddTraits(.isHeader)
  }

  private func row(_ p: Pick, first: Bool = false) -> some View {
    SetRow(label: p.label, value: p.choices.first { $0.value == p.value }?.word ?? "", id: p.id, rule: !first) {
      pick = p
    }
  }

  private func onOff(_ label: String, id: String, _ on: Bool, set: @escaping (Bool) -> Void) -> Pick {
    Pick(
      label: label, id: id, choices: [("on", SettingsTabWords.on), ("off", SettingsTabWords.off)],
      value: on ? "on" : "off", set: { set($0 == "on") })
  }

  /// A choice's card: one big button a choice, the picked one ink; a tap picks and closes.
  private func choices(_ p: Pick) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(p.choices, id: \.value) { c in
        let on = c.value == p.value
        Button {
          p.set(c.value)
          pick = nil
        } label: {
          Text(c.word).font(displayFont(21, relativeTo: .title3))
            .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(on ? Color.woodInk : Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(c.word)
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("\(p.id)-\(c.value)")
      }
      if let note = p.note {
        Text(note).font(bodyFont(15, relativeTo: .callout)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(p.label)
  }

  private func run(_ fn: @escaping @MainActor () async throws -> Void) {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await fn()
        said = ""
      } catch {
        said = AccountWords.of(error)
      }
    }
  }

  private func signOut() {
    busy = true
    Task { @MainActor in
      defer { busy = false }
      do {
        try await model.account.signOut(everywhere: false)
      } catch {}
      // the device is signed out whatever the api said
      said = gameText("Signed out.")
    }
  }

  private func download() {
    run {
      let text = try await model.account.api.exportData()
      let url = URL.temporaryDirectory.appending(path: "throwing-wood-account.json")
      try Data(text.text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
      exported = ExportedData(url: url)
    }
  }
}

/// A white section with an ink line (the web's `.lk-set-sec`).
private struct SetSection: ViewModifier {
  func body(content: Content) -> some View {
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: 2))
  }
}

/// One row: the label, the value, the chevron; a wood rule above every row but the first.
struct SetRow: View {
  let label: String
  let value: String
  let id: String
  var chevron = true
  /// The wood rule above: every row but a section's first.
  var rule = true
  let action: (() -> Void)?
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let name = Text(label).font(bodyFont(16, .semibold, relativeTo: .body)).foregroundStyle(Color.woodInk)
    let words = Text(value).font(bodyFont(16, .bold, relativeTo: .body)).foregroundStyle(Color.woodMuted)
      .lineLimit(1).minimumScaleFactor(0.85).truncationMode(.middle)
      .accessibilityIdentifier("\(id)-value")
    let face = HStack(spacing: 10) {
      // a value too long to sit beside its label (Apple's hidden addresses) goes under it
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          name.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
          words
        }
        VStack(alignment: .leading, spacing: 2) {
          name.fixedSize(horizontal: false, vertical: true)
          if !value.isEmpty { words }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
      }
      if chevron { Chevron() }
    }
    .padding(.leading, 14).padding(.trailing, 12)
    .frame(maxWidth: .infinity, minHeight: 52)
    .overlay(alignment: .top) { if rule { Rectangle().fill(HomeLook.wood).frame(height: 2) } }
    .contentShape(Rectangle())
    Group {
      if let action {
        Button(action: action) { face }.buttonStyle(.gamePlain)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(label)
          .accessibilityValue(value)
          .accessibilityAddTraits(.isButton)
      } else {
        face.accessibilityElement(children: .combine)
      }
    }
    .accessibilityIdentifier(id)
  }
}
