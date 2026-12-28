import KubbPitch
import SwiftUI

/// What a finished game of a mode paid this account, or what stands there until it is known
/// (the web's modes/paid.js).
public struct ModePaid: Equatable, Sendable {
  public struct Level: Equatable, Sendable, Identifiable { public let id, name, level: String }
  /// In place of the chips: "Counting your chips…", or why there are none.
  public var words: String?
  public var chips = 0
  public var badges: [Level] = []
  /// A guest's strip, with SIGN IN under its words.
  public var guest = false
  /// All of it as lines of text.
  public var said = ""
  public init(words: String? = nil, chips: Int = 0, badges: [Level] = [], guest: Bool = false, said: String? = nil) {
    self.words = words
    self.chips = chips
    self.badges = badges
    self.guest = guest
    self.said = said ?? words ?? (chips > 0 ? ChipsWords.paid(chips) : "")
  }
}

#if os(iOS)
/// The ways on from a finished game. `again` is nil where the mode takes no new game.
struct ModeEndWays {
  struct Way { let id: String; var off = false; let run: () -> Void }
  var again: Way?
  /// "Play something else", with everyone on the pitch.
  var other: (() -> Void)?
  let home: Way
  var games: (() -> Void)?
}

/// The page a mode's game ends on, each mode's as on the web: Power's paper card, baseball's
/// whole page, and over a race a shade with the words straight on it.
struct ModeEnd<Content: View, Paid: View>: View {
  enum Look { case power, baseball, race }
  let look: Look
  var eyebrow = ""
  let title: String
  let detail: String?
  var won = false
  let size: CGSize
  let ways: ModeEndWays
  /// A race's table on a phone on its side, where it stands beside the words.
  var beside: AnyView?
  @ViewBuilder let content: Content
  @ViewBuilder let paid: Paid

  var body: some View {
    Group {
      switch look {
      case .power: power
      case .baseball: baseball
      case .race: race
      }
    }
    .environment(\.handCard, true)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }

  // MARK: Power (the web's power/style.css .pw-sheet, .pw-page)

  private var power: some View {
    ZStack {
      Color(.sRGB, red: 22 / 255, green: 15 / 255, blue: 18 / 255, opacity: 0.62).ignoresSafeArea()
      VStack(spacing: 0) {
        ViewThatFits(in: .vertical) {
          powerWords
          ScrollView { powerWords }
        }
        row.padding(.horizontal, 22).padding(.bottom, 22)
      }
      .foregroundStyle(PowerLook.ink)
      .background(PowerLook.paper, in: RoundedRectangle(cornerRadius: 22))
      .frame(maxWidth: 480 * HandScale.of)
      .padding(14)
      .environment(\.colorScheme, .light)
    }
  }
  private var powerWords: some View {
    VStack(alignment: .leading, spacing: 18) {
      heading.font(.setupDisplay(44)).fixedSize(horizontal: false, vertical: true)
      if let detail { Text(detail).font(.setup(16)).fixedSize(horizontal: false, vertical: true) }
      content
      paid.frame(maxWidth: .infinity) // in the middle, as the web's .paid-chips
      others
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding([.horizontal, .top], 22).padding(.bottom, 18)
  }

  // MARK: Baseball

  private var baseball: some View {
    BaseballPage(eyebrow: eyebrow, title: title, titleID: "hand.endTitle", status: detail, size: size) {
      content
      paid.frame(maxWidth: .infinity) // in the middle, as the web's .paid-chips
    } foot: {
      VStack(spacing: 10) { others; row }
    }
  }

  /// HOME, GAMES and PLAY AGAIN, the last taking the room that is left, or a row of its own.
  private var row: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) {
        links
        again.frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity)
      }
      VStack(alignment: .trailing, spacing: 10) {
        HStack(spacing: 10) { links }
        again.frame(maxWidth: .infinity)
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
  }
  @ViewBuilder private var links: some View {
    Button(big(gameText("Home")), action: ways.home.run).disabled(ways.home.off)
      .buttonStyle(SetupLink()).fixedSize().accessibilityIdentifier(ways.home.id).backMark()
    if let games = ways.games {
      Button(big(gameText("Games")), action: games)
        .buttonStyle(SetupButton()).fixedSize().accessibilityIdentifier("hand.games")
    }
  }
  @ViewBuilder private var again: some View {
    if let way = ways.again {
      Button(action: way.run) { Text(big(gameText("Play again"))).frame(maxWidth: .infinity) }
        .disabled(way.off).buttonStyle(SetupButton(go: true)).accessibilityIdentifier(way.id)
    }
  }
  @ViewBuilder private var others: some View {
    if let other = ways.other {
      Button(big(gameText("Play something else")), action: other)
        .buttonStyle(SetupLink()).accessibilityIdentifier("hand.other")
    }
  }
  private func big(_ words: String) -> String { words.uppercased(with: ScreenWords.shared.locale(english: "en")) }
  private var heading: some View {
    Text(title).accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.endTitle")
  }

  // MARK: A race (the web's speed/style.css .sp-end)

  private var race: some View {
    ZStack {
      LinearGradient(colors: [RaceLook.ink.opacity(0.74), RaceLook.ink.opacity(0.84)], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
      if let beside { raceBeside(beside) } else { raceStack }
    }
    .foregroundStyle(RaceLook.paper)
  }
  /// The words at the left, the table and the ways on at the right (the web's `.sp-end-in`
  /// under 500 px tall).
  private func raceBeside(_ table: AnyView) -> some View {
    HStack(spacing: 28) {
      ViewThatFits(in: .vertical) {
        raceWords.fixedSize(horizontal: true, vertical: false)
        ScrollView { raceWords }.scrollIndicators(.hidden)
      }
      .frame(maxWidth: 300)
      VStack(spacing: 10) {
        ViewThatFits(in: .vertical) {
          table
          ScrollView { table }.scrollIndicators(.hidden)
        }
        HStack(spacing: 18) { rematch; raceLinks }
      }
      .frame(maxWidth: 440)
    }
    .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 10)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
  private var raceStack: some View {
      VStack(spacing: 12) {
        ViewThatFits(in: .vertical) {
          raceWords
          ScrollView { raceWords }.scrollIndicators(.hidden)
        }
        .frame(maxHeight: roomy ? nil : .infinity, alignment: .bottom)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 18) { rematch; HStack(spacing: 18) { raceLinks } }
          VStack(spacing: 4) { rematch; ViewThatFits(in: .horizontal) { HStack(spacing: 18) { raceLinks }; VStack(spacing: 0) { raceLinks } } }
        }
      }
      .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 18)
      .frame(maxWidth: (roomy ? 640 : 560) * HandScale.of, maxHeight: .infinity)
  }
  /// A big window has it in its middle, a narrow screen at the foot (the web's `.sp-end-in`
  /// from 900 by 560).
  private var roomy: Bool { size.width >= 900 && size.height >= 560 }
  private var raceWords: some View {
    VStack(spacing: beside == nil ? 8 : 2) {
      InkWord(text: title, size: beside != nil ? 34 : min(46, max(34, size.width * 0.12)) * HandScale.of, color: won ? RaceLook.me : RaceLook.paper, edge: 4, wraps: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.endTitle")
      if let detail {
        InkWord(text: detail, size: 18 * HandScale.of, edge: 2.5, wraps: true)
          .accessibilityElement(children: .ignore).accessibilityLabel(detail)
      }
      content
      paid
    }
    .frame(maxWidth: beside == nil ? .infinity : nil)
  }
  @ViewBuilder private var rematch: some View {
    if let way = ways.again {
      Button(big(gameText("Play again")), action: way.run)
        .disabled(way.off).buttonStyle(RaceButton(main: true)).accessibilityIdentifier(way.id)
    }
  }
  @ViewBuilder private var raceLinks: some View {
    if let other = ways.other {
      Button(gameText("Play something else"), action: other).buttonStyle(RaceButton()).accessibilityIdentifier("hand.other")
    }
    Button(gameText("Home"), action: ways.home.run).disabled(ways.home.off)
      .buttonStyle(RaceButton()).accessibilityIdentifier(ways.home.id).backMark()
    if let games = ways.games {
      Button(gameText("Games"), action: games).buttonStyle(RaceButton()).accessibilityIdentifier("hand.games")
    }
  }
}

/// PLAY AGAIN over a race, and its links.
private struct RaceButton: PrimitiveButtonStyle {
  var main = false
  func makeBody(configuration: Configuration) -> some View {
    Button(configuration).buttonStyle(Look(main: main))
      .overlay(HandMarker(main: main, trigger: configuration.trigger).allowsHitTesting(false).accessibilityHidden(true))
  }
  private struct Look: ButtonStyle {
    let main: Bool
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, main: main) }
  }
  private struct Face: View {
    let configuration: ButtonStyleConfiguration
    let main: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      let down = configuration.isPressed && enabled
      Group {
        if main {
          configuration.label.font(.setupDisplay(32)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(RaceLook.ink)
            .padding(.horizontal, 28).frame(minWidth: 220, minHeight: 60)
            .background(RaceLook.me, in: Capsule())
            .overlay(Capsule().strokeBorder(RaceLook.ink, lineWidth: 4))
            .offset(x: down ? 3 : 0, y: down ? 3 : 0)
            .background(Capsule().fill(RaceLook.ink).offset(x: 4, y: 4))
        } else {
          configuration.label.font(.setup(17, .bold)).underline().foregroundStyle(RaceLook.paper)
            .padding(.horizontal, 6).frame(minHeight: 44).fixedSize().contentShape(Rectangle())
            .opacity(down ? 0.6 : 1)
        }
      }
      .compositingGroup()
      .opacity(enabled ? 1 : 0.55)
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
  }
}
#endif
