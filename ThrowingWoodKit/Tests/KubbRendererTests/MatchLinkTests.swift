import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// SHARE's link card (MatchLink, the web's openShareCard): the link it copies and when it
/// stays open over a pitch. It asks nothing of the network.
@Suite struct MatchLinkTests {
  @Test func aTaggedMatchGoesByItsTagAndAnyOtherByItsPitch() {
    #expect(MatchLink(code: "abcdefgh23", tag: "#K7QM3RXT").link.absoluteString == "https://play.throwingwood.com/t/K7QM3RXT")
    #expect(MatchLink(code: "abcdefgh23").link.absoluteString == "https://play.throwingwood.com/p/abcdefgh23")
    // a pitch's match opens itself, not the pitch's latest (the web's linkFor)
    #expect(MatchLink(code: "abcdefgh23", match: FinishedMatch(n: 2, hash: nil)).link.absoluteString == "https://play.throwingwood.com/p/abcdefgh23#2")
    #expect(MatchLink(code: "abcdefgh23", tag: "nope").link == PitchEndpoints.link("abcdefgh23"))
  }

  @Test func itStaysWhileThePitchIsOnItsMatchAndClosesWhenANewOneStarts() {
    let two = FinishedMatch(n: 2, hash: "\"h\"")
    let card = MatchLink(code: "abcdefgh23", match: two)
    #expect(card.staysOpen(on: .connecting, finished: nil))
    #expect(card.staysOpen(on: .reconnecting, finished: nil))
    #expect(card.staysOpen(on: .lobby, finished: nil))
    #expect(card.staysOpen(on: .match, finished: two))
    #expect(!card.staysOpen(on: .match, finished: nil))
    #expect(!card.staysOpen(on: .match, finished: FinishedMatch(n: 3, hash: nil)))
    #expect(MatchLink(code: "abcdefgh23").staysOpen(on: .match, finished: two))
    #expect(!card.staysOpen(on: .notFound, finished: two))
    #expect(!card.staysOpen(on: .replaced, finished: two))
  }

  @Test func theWordsAreTheWebs() {
    #expect(LinkWords.title == "Share this match")
    #expect(LinkWords.copyLink == "COPY LINK")
    #expect(LinkWords.copied == "Copied the link.")
    #expect(LinkWords.back == "BACK")
  }
}
