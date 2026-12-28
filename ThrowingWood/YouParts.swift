import KubbPitch
import KubbRenderer
import SwiftUI

// The parts the 3.0 polish's pages share (the web's src/ui/you.js): a section's head, a
// player's row, a pitch's row, the tag with COPY, the newest badges on a shelf, and
// asking first (the Confirms board).

/// A section's head: the label at the left, a muted count at the right.
struct SectionHead: View {
  let label: String
  var right: String? = nil
  /// The label in ink rather than grey.
  var ink = false
  init(_ label: String, right: String? = nil, ink: Bool = false) {
    self.label = label
    self.right = right
    self.ink = ink
  }
  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(label).font(bodyFont(16, .semibold)).foregroundStyle(ink ? Color.woodInk : Color.woodMuted)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 8)
      if let right { Text(right).font(bodyFont(14)).foregroundStyle(Color.woodMuted) }
    }
  }
}

/// One player as a row: the face, the name, a line under it or a note at the right, and
/// the chevron when the row opens them.
struct PersonRow: View {
  let name: String
  let king: String?
  /// A face that is not a card's (a bot's, a guest's); else the card's `king`.
  var face: PitchFace? = nil
  var line: String? = nil
  var note: String? = nil
  var chevron = false
  var body: some View {
    HStack(spacing: 12) {
      Group {
        if let face {
          FacePicture(face: face, size: 40)
        } else {
          AvatarPicture(king: king?.isEmpty == false ? king : "day", size: 40)
        }
      }
      .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 1) {
        Text(name).font(bodyFont(17, .bold)).foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.7)
        if let line, !line.isEmpty { Text(line).font(bodyFont(14)).foregroundStyle(Color.woodMuted) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if let note { Text(note).font(bodyFont(14)).foregroundStyle(Color.woodMuted) }
      if chevron {
        Image(systemName: "chevron.right").font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.woodInk)
          .accessibilityHidden(true)
      }
    }
    .frame(minHeight: TW.touch)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

/// One pitch as a row: its scene's picture, its name (else its tag as a chip), a line,
/// a note at the right and the chevron. The whole row is the tap; rows carry no buttons.
struct YouPitchRow: View {
  let model: GameModel
  let scene: String?
  let name: String?
  let tag: String?
  let line: String
  /// The part of the line said in ink (Your pitches' "Closes in 9 days").
  var fades: String? = nil
  var note: String? = nil
  var chevron = true
  var body: some View {
    HStack(spacing: 12) {
      PitchPicture(model: model, scene: scene ?? "day", size: CGSize(width: 88, height: 56))
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline) {
          if let name {
            Text(name).font(displayFont(20, relativeTo: .title3)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.6)
          } else if let tag {
            TagChip(tag: tag)
          } else {
            Text(YourPitchesWords.aPitch).font(displayFont(20, relativeTo: .title3))
          }
          Spacer(minLength: 4)
          if let note { Text(note).font(bodyFont(14)).foregroundStyle(Color.woodMuted) }
        }
        lineText.font(bodyFont(14)).fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if chevron {
        Image(systemName: "chevron.right").font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.woodInk)
          .accessibilityHidden(true)
      }
    }
    .frame(minHeight: TW.touch)
    .padding(.top, 2).padding(.bottom, 4)  // 8 over and 10 under with the row's own (the web's .you-row)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

extension YouPitchRow {
  /// The line in muted grey, its `fades` part in bold ink.
  fileprivate var lineText: Text {
    guard let fades, let r = line.range(of: fades) else { return Text(line).foregroundStyle(Color.woodMuted) }
    return Text("\(Text(String(line[..<r.lowerBound])).foregroundStyle(Color.woodMuted))\(Text(fades).bold().foregroundStyle(Color.woodInk))\(Text(String(line[r.upperBound...])).foregroundStyle(Color.woodMuted))")
  }
}

/// A tag as a chip with COPY beside it (the board's "#PK7MPQ2R COPY").
struct TagCopy: View {
  let tag: String
  var id = "tag"
  /// In a line of words (the web's .tag-text and .tag-copy), not a plate and a link.
  var small = false
  @State private var copied = false
  @State private var timer: Task<Void, Never>?
  var body: some View {
    if let shown = Tags.read(tag) {
      HStack(spacing: 8) {
        if small {
          Text(shown).font(bodyFont(14, .bold, relativeTo: .footnote).monospacedDigit()).tracking(0.5)
            .foregroundStyle(Color.woodMuted).textSelection(.enabled).fixedSize().accessibilityIdentifier(id)
        } else {
          TagChip(tag: shown).textSelection(.enabled).accessibilityIdentifier(id)
        }
        Button {
          UIPasteboard.general.string = shown
          copied = true
          timer?.cancel()
          timer = Task {
            try? await Task.sleep(for: Tags.copiedFor)
            if !Task.isCancelled { copied = false }
          }
        } label: {
          if small {
            Text(copied ? Tags.copied : Tags.copy).font(bodyFont(11, .bold, relativeTo: .caption2)).tracking(0.66)
              .foregroundStyle(copied ? Color.woodInk : Color.woodMuted).lineLimit(1).fixedSize()
              .padding(.horizontal, 8).padding(.vertical, 3)
              .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(copied ? Color.woodInk : Color.woodHairline, lineWidth: 2))
              // the plate is the web's; the touch reaches past it
              .contentShape(Rectangle().inset(by: -12))
          } else {
            Text(copied ? Tags.copied : Tags.copy).font(displayFont(16, relativeTo: .callout)).underline()
              .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
              .frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
          }
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(copied ? Tags.copied : Tags.copyLabel(shown))
        .accessibilityIdentifier("\(id)-copy")
      }
    }
  }
}

/// The newest earned badges in a row that scrolls sideways, then an ALL tile (the web's
/// `badgeShelf`); "No badges yet." when there are none. `own`: your own ("8 of 27"), else
/// another player's ("12").
struct BadgeShelf: View {
  let board: BadgeBoard
  let own: Bool
  let open: (String?) -> Void
  var body: some View {
    let earned = board.badges.filter { $0.level > 0 }
    let newest = board.newest(YouWords.shelfShows)
    VStack(alignment: .leading, spacing: 8) {
      SectionHead(
        YouWords.badges,
        right: earned.isEmpty
          ? nil : own ? YouWords.badgesOwn(earned.count, of: board.badges.count) : YouWords.badgesTheirs(earned.count))
      if earned.isEmpty {
        Text(own ? YouWords.noBadgesOwn : YouWords.noBadgesTheirs).helperText()
          .accessibilityIdentifier("you-badges-none")
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(alignment: .top, spacing: 10) {
            ForEach(newest) { b in
              Button {
                open(b.id)
              } label: {
                VStack(spacing: 3) {
                  BadgeCoin(badge: b.id, level: b.level, size: 64, steps: b.steps)
                  // one long word ("Motståndare") gets smaller; it never breaks inside
                  Text(b.displayName).font(bodyFont(14, .bold)).multilineTextAlignment(.center)
                    .lineLimit(b.displayName.contains(" ") ? 2 : 1).minimumScaleFactor(0.7)
                  Text(BadgeWords.level(b)).font(bodyFont(14))
                    .foregroundStyle(Color.woodMuted)
                }
                .foregroundStyle(Color.woodInk)
                .frame(width: 84)
                .contentShape(Rectangle())
              }
              .buttonStyle(.gamePlain)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel("\(b.displayName), \(BadgeWords.level(b))")
              .accessibilityAddTraits(.isButton)
              .accessibilityIdentifier("you-badge")
            }
            Button {
              open(nil)
            } label: {
              VStack(spacing: 3) {
                Text("\(own ? board.badges.count : earned.count)").font(displayFont(24))
                  .frame(width: 64, height: 64)
                  .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
                Text(YouWords.all).font(displayFont(16))
              }
              .foregroundStyle(Color.woodInk)
              .frame(width: 84)
              .contentShape(Rectangle())
            }
            .buttonStyle(.gamePlain)
            .accessibilityLabel(YouWords.all)
            .accessibilityIdentifier("you-badges-all")
          }
          .padding(.vertical, 2)
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("you-badges")
  }
}

/// Asking first (the Confirms board): a short sheet, the title asks, the lines say what
/// stops and what stays, CANCEL (quiet, left, the default) and the act (plain, right,
/// never marigold). The act's failure is said in the sheet.
struct AskFirst: View {
  let title: String
  let lines: [String]
  let act: String
  let test: String
  let onAct: () async throws -> Void
  let sayFail: (Error) -> String
  @Environment(\.dismiss) private var dismiss
  @State private var said = ""
  @State private var busy = false
  @State private var height: CGFloat = 260

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title).font(displayFont(26, relativeTo: .title2)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("\(test)-title")
      ForEach(lines, id: \.self) { Text($0).font(bodyFont(16)).fixedSize(horizontal: false, vertical: true) }
      if !said.isEmpty { Text(said).helperText().accessibilityIdentifier("\(test)-said") }
      HStack(spacing: 12) {
        QuietButton(PitchCardWords.cancel) { dismiss() }
          .disabled(busy)
          .accessibilityIdentifier("\(test)-no")
        Spacer(minLength: 0)
        Button {
          Task {
            busy = true
            said = ""
            defer { busy = false }
            do {
              try await onAct()
              dismiss()
            } catch {
              said = sayFail(error)
            }
          }
        } label: {
          Text(act)
        }
        .buttonStyle(WoodButton())
        .disabled(busy)
        .accessibilityIdentifier("\(test)-yes")
      }
      .padding(.top, 6)
    }
    .padding(22)
    .frame(maxWidth: 520, alignment: .leading)
    .background(GeometryReader { g in Color.clear.preference(key: AskHeight.self, value: g.size.height) })
    .onPreferenceChange(AskHeight.self) { height = $0 + 20 }
    .presentationDetents([.height(height)])
    .presentationBackground(Color.woodPaper)
    .presentationCornerRadius(20)
    .interactiveDismissDisabled(busy)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("\(test)-confirm")
  }

  private struct AskHeight: PreferenceKey {
    static let defaultValue: CGFloat = 260
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
  }
}
