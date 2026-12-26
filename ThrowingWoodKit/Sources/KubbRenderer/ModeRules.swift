import CoreGraphics

/// Power Kubb's Earn beside Spend: on a page wide enough for two of the web's 270 px columns (a
/// phone on its side), never on its 600 px card. A television's card is wide and cannot scroll.
enum RulesColumns {
  #if os(tvOS)
    static let television = true
  #else
    static let television = false
  #endif
  static func two(card: Bool, width: CGFloat, television: Bool = television) -> Bool {
    television || !card && width >= 600
  }
}

#if os(iOS) || os(tvOS)
import ImageIO
import KubbPitch
import SwiftUI

/// How a mode plays, on one page that looks the same in every mode: its name on wood, its
/// rules on paper, and GOT IT at the foot, always on the screen (the web's
/// src/modes/rules-page.js and each mode's `how`). The whole screen on a phone, a card of its
/// own height where there is room.
public struct ModeRules<Go: View>: View {
  let id: String
  let card: Bool
  @ViewBuilder let go: Go
  @State private var size: CGSize = .zero

  /// `card`: there is room for one (the web's 700 by 600).
  public init(id: String, card: Bool, @ViewBuilder go: () -> Go) {
    self.id = id
    self.card = card
    self.go = go()
  }

  /// Wider on a television, where the arrows cannot scroll a card: every rule shows at once.
  private static var width: CGFloat {
    #if os(tvOS)
      1340
    #else
      600 * HandScale.of
    #endif
  }

  public static var gotIt: String { gameText("GOT IT") }

  private var words: (title: String, lead: String?, label: String) {
    switch id {
    case "baseball":
      ("Baseball Kubb", gameText("Kubb in turns, with innings and runs: not baseball with a bat. Same wood, same throw."),
       gameText("How Baseball Kubb plays"))
    case "power":
      ("Power Kubb", gameText("It is Kubb, and what you do on the pitch fills your meter. Spend it on a move before you throw."),
       gameText("How Power Kubb plays"))
    default: ("King Race", nil, "King Race")
    }
  }

  public var body: some View {
    let words = words
    if card {
      ZStack {
        Color(red: 22 / 255, green: 19 / 255, blue: 15 / 255).opacity(0.45).ignoresSafeArea().accessibilityHidden(true)
        page(words)
          .clipShape(RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.setupInk, lineWidth: 3))
          .background(RoundedRectangle(cornerRadius: 10).fill(Color.setupInk).offset(x: 6, y: 6))
          .frame(maxWidth: Self.width)
          .padding(24)
      }
    } else {
      page(words).background(Color.setupPaper.ignoresSafeArea())
    }
  }

  private func page(_ words: (title: String, lead: String?, label: String)) -> some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 5) {
        Text(words.title).font(.setupDisplay(38)).accessibilityAddTraits(.isHeader)
        if let lead = words.lead { Text(lead).font(.setup(15)) }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 16).padding(.vertical, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background { Color.rulesWood.ignoresSafeArea(edges: card ? [] : [.top, .horizontal]) }
      Rectangle().fill(Color.setupInk).frame(height: 3)
      ScrollView {
        rules.padding(.horizontal, id == "power" ? 18 : 16).padding(.vertical, 14)
          .frame(maxWidth: .infinity, alignment: .leading)
          .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
      }
      .scrollBounceBehavior(.basedOnSize)
      // a card is as high as its rules, where they fit
      .frame(maxHeight: card ? max(size.height, 1) : .infinity)
      go.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
    }
    .foregroundStyle(Color.setupInk)
    .background(Color.setupPaper)
    .environment(\.colorScheme, .light)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(words.label)
    .accessibilityIdentifier("mode-rules")
  }

  @ViewBuilder private var rules: some View {
    switch id {
    case "baseball": BaseballRules(innings: ModeSetupCard.innings())
    case "power": PowerRules(columns: RulesColumns.two(card: card, width: size.width))
    default: SpeedRules()
    }
  }
}

private struct BaseballRules: View {
  let innings: Int
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let count = BaseballWords.count(innings), cap = count.prefix(1).uppercased() + count.dropFirst()
    VStack(alignment: .leading, spacing: 11) {
      row(gameText("\(cap) innings"), gameText("Away bats in the top of each inning, home in the bottom.")) {
        HStack(spacing: 2) {
          ForEach(1...innings, id: \.self) { n in
            Rectangle().fill(n == innings ? Color.setupGo : .setupInk)
              .overlay { if n == innings { Rectangle().strokeBorder(Color.setupInk, lineWidth: 2) } }
          }
        }
        .frame(height: 16)
      }
      row(gameText("Six batons, three strikes"), gameText("A half ends after six batons, or sooner on three misses.")) {
        VStack(spacing: 6) {
          HStack(spacing: 3) {
            ForEach(0..<6, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).fill(Color.rulesWood).strokeBorder(Color.setupInk, lineWidth: 2).frame(width: 8, height: 14) }
          }
          HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
              Circle().fill(Color(red: 226 / 255, green: 72 / 255, blue: 61 / 255))
                .strokeBorder(Color.setupInk, lineWidth: 2).frame(width: 13, height: 13)
            }
          }
        }
      }
      row(gameText("A baseline kubb is a run"),
          gameText("Clear the field kubbs first. One on the baseline is red, and is no run. A base that falls with the last one counts only if the baton hit the field kubb first.")) { drawn(0) }
      row(gameText("King: a run and a reset"),
          gameText("Once your targets are down, even on a rebound: a run, a king, the pitch stands again and your half goes on.")) { drawn(1) }
      row(gameText("An early king gives a run away"),
          gameText("Too soon, and the other side gets the run and the king. The pitch stands again and your half is over.")) { drawn(2) }
      row(gameText("No advantage line"), gameText("The side that defended puts a field kubb left standing anywhere on its baseline.")) { drawn(3) }
      row(gameText("The last inning never runs dry"),
          gameText("Batons keep coming until three strikes. Tied after \(count)? Most kings wins, then a throw-off: one baton each, away first.")) {
        Text(BaseballWords.ordinal(innings)).font(.setupDisplay(34)).lineLimit(1).minimumScaleFactor(0.5)
      }
    }
  }

  private func row(_ title: String, _ text: String, @ViewBuilder _ picture: () -> some View) -> some View {
    let words = VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.setupDisplay(22))
      Text(text).font(.setup(15)).foregroundStyle(Color.rulesMuted)
    }
    .fixedSize(horizontal: false, vertical: true)
    let shown = picture().frame(width: 72).scaleEffect(HandScale.of).frame(width: 72 * HandScale.of).accessibilityHidden(true)
    return Group {
      if type.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 6) { shown; words }
      } else {
        HStack(spacing: 12) { shown; words }
      }
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func drawn(_ n: Int) -> some View {
    if let image = HomeArt.rule(n) {
      Image(decorative: image, scale: 4).resizable().scaledToFit()
    }
  }
}

private struct PowerRules: View {
  let columns: Bool
  // Before a game there is no price to tell: the names in the web's order.
  private var moves: [(id: String, name: String, does: String)] {
    [
      ("lowg", gameText("Low G's"), gameText("This throw floats at half gravity")),
      ("giant", gameText("Giant Baton"), gameText("Twice as long, for one throw")),
      ("bonus", gameText("Bonus Baton"), gameText("One more baton this turn")),
      ("shield", gameText("Kubb Shield"), gameText("Saves one of your kubbs once")),
      ("boulder", gameText("Boulder"), gameText("Blocks their next turn")),
      ("bomb", gameText("Bomb Baton"), gameText("Blows up where it stops")),
      ("bandit", gameText("Baton Bandit"), gameText("Take a baton from their next turn")),
      ("heal", gameText("Heal a Kubb"), gameText("Stand a fallen kubb back up")),
    ]
  }
  private var earns: [(String, Int)] {
    [
      (gameText("Throw a baton"), 10), (gameText("Topple a field kubb"), 20), (gameText("Topple a baseline kubb"), 50),
      (gameText("Each extra kubb with one baton"), 20), (gameText("Lose a baseline kubb"), 20),
    ]
  }
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    if columns && !type.isAccessibilitySize {
      HStack(alignment: .top, spacing: 28) {
        earn.frame(maxWidth: .infinity, alignment: .leading)
        spend.frame(maxWidth: .infinity, alignment: .leading)
      }
    } else {
      VStack(alignment: .leading, spacing: 18) { earn; spend }
    }
  }

  private var earn: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(gameText("Earn")).font(.setupDisplay(26)).accessibilityAddTraits(.isHeader)
      ForEach(earns, id: \.0) { what, much in
        HStack(alignment: .firstTextBaseline, spacing: 14) {
          Text(what).font(.setup(15)).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
          Text(verbatim: "+\(much)").font(.setupDisplay(21))
        }
        .accessibilityElement(children: .combine)
      }
      Text(gameText("One move a baton. The meter holds \(600). Topple the king early and you still lose, whatever knocked him over."))
        .font(.setup(15)).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
    }
  }

  private var spend: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(gameText("Spend")).font(.setupDisplay(26)).accessibilityAddTraits(.isHeader)
      ForEach(moves, id: \.id) { move in
        HStack(spacing: 10) {
          PowerIcon(id: move.id, size: 38 * HandScale.of).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 1) {
            Text(move.name).font(.setupDisplay(19))
            Text(move.does).font(.setup(14))
          }
          .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// From Home both games: King Race's rules, and Kubb 99's under its own line.
private struct SpeedRules: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      list([
        gameText("You and your opponent each get a pitch of your own, side by side, and as many batons as you can throw."),
        gameText("At GO, knock down your five baseline kubbs. Every throw is from your baseline."),
        gameText("Then the king. First king down wins."),
        gameText("Topple the king before your five are down and you are out."),
        gameText("After five minutes, the most kubbs down wins."),
      ])
      Text(gameText("Last one standing of eight")).font(.setupDisplay(24)).padding(.top, 4)
        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
      list([
        gameText("\(8) players, each on their own pitch, all at once. The last one in wins."),
        gameText("A kubb you knock down flies to a rival, or stops one coming at you."),
        gameText("Kubbs sent to you stand in your field, with their sender's number. Take those first, then your five, then the king."),
        gameText("Your field holds \(5). One more and your pitch cracks. \(3) cracks and you are out."),
        gameText("Clear it all, king too, to mend a crack and send more."),
        gameText("King down early and you are out. Later on, each kubb sends more."),
      ])
    }
  }

  private func list(_ rules: [String]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(rules.indices, id: \.self) { n in
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(verbatim: "\(n + 1).").font(.setup(16, .heavy)).frame(minWidth: 18 * HandScale.of, alignment: .trailing)
          Text(rules[n]).font(.setup(16)).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

private extension Color {
  static let rulesWood = Color(red: 236 / 255, green: 208 / 255, blue: 154 / 255)
}

extension Color {
  /// The quiet ink on the game's paper cards.
  static let rulesMuted = Color(red: 91 / 255, green: 74 / 255, blue: 44 / 255)
}
#endif
