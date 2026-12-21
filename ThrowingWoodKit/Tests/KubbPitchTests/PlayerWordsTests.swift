import Testing

@testable import KubbPitch

// The web's tests/net/finding.test.mjs (`cardOf`) and tests/game/finding-client.test.mjs
// "tap a name": a card's city and badges read strictly, the sheet's lines.
@Suite struct PlayerWordsTests {
  @Test func aCardWithoutCityOrBadgesIsAsBefore() throws {
    let m = try JSONNode.parse(#"{"card":{"signedIn":true,"name":"Salty Moss","king":"beach","country":"Sweden"}}"#)
    #expect(MemberCard.of(m) == MemberCard(name: "Salty Moss", king: "beach", country: "Sweden"))
  }

  @Test func theCityAndBadgesAreReadStrictly() throws {
    let m = try JSONNode.parse(
      #"{"card":{"signedIn":true,"name":"Salty Moss","king":"beach","country":"Sweden","city":{"name":"Göteborg","region":"Västra Götaland"},"badges":{"double":[21,2],"played":[3,1],"bad-id":[1,1],"triple":[1,4],"winner":[-1,1],"half":[1.5,1],"won":[2]}}}"#)
    let card = try #require(MemberCard.of(m))
    #expect(card.city == "Göteborg")
    #expect(card.place == "Göteborg, Sweden")
    #expect(card.badges == ["double": BadgeCount(21, 2), "played": BadgeCount(3, 1)])
    #expect(PlayerWords.cardLine(avatar: "Beach king", card: card) == "Beach king · Göteborg, Sweden")
  }

  @Test func aCityWithoutANameIsNone() throws {
    let m = try JSONNode.parse(#"{"card":{"signedIn":true,"name":"A","king":"day","country":"","city":{"name":""},"badges":{}}}"#)
    let card = try #require(MemberCard.of(m))
    #expect(card.city == nil)
    #expect(card.badges == nil)
    #expect(card.place == "")
    #expect(PlayerWords.cardLine(avatar: nil, card: card) == "")
  }

  @Test func theTeamLine() {
    #expect(PlayerWords.teamLine(side: "B", levels: 31) == "Team B · 31 levels of badges")
    // the web's #409: words, not a nought
    #expect(PlayerWords.teamLine(side: "A", levels: 0) == "Team A · No badges yet")
    #expect(LobbyWords.noneWatching == "No one watching" && PinWords.noPin == "No PIN")
    #expect(JoinWords.lead == "The code at the end of the host's link, or paste the whole link.")
    #expect(PlayerWords.teamLine(side: nil, levels: 1) == "1 level of badges")
    #expect(PlayerWords.teamLine(side: "A", levels: nil) == "Team A")
  }
}
