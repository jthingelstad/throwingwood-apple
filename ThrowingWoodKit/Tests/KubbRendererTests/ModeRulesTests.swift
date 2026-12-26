import CoreGraphics
import Testing

@testable import KubbRenderer

/// Power Kubb's rules stand as the web's do (its `.pw-how`): one column on the card, two on a
/// page wide enough for them. A television always has two, since it cannot scroll a card.
struct ModeRulesTests {
  @Test func powersTwoColumnsNeedAWidePage() {
    #expect(!RulesColumns.two(card: true, width: 600, television: false))
    #expect(!RulesColumns.two(card: true, width: 900, television: false))
    #expect(!RulesColumns.two(card: false, width: 390, television: false))
    #expect(RulesColumns.two(card: false, width: 750, television: false))
    #expect(RulesColumns.two(card: true, width: 1340, television: true))
  }
}
