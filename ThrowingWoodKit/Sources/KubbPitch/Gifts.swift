import Foundation

// Gifts (Throwing Wood 3.2; Jamie, 2026-12-18: "Build it into 3.2"): chips, and at most one
// emote, that Throwing Wood gave a signed-in player rather than play earning them. The
// web's src/net/news.js and the pure half of src/ui/look/gift.jsx (`giftView`, GIFT_TEXT);
// the contract is backend/api/API.md "Gifts (Throwing Wood 3.2)" and "The gift screen".
// The api pays a gift as the account's chips settle; `account/news` lists the ones
// received and not yet seen, and `account/news/seen` marks them seen on every device. The
// words of a gift (its title and message) are the server's, never the app's.

/// One gift received and not yet seen (`{ id, kind: "gift", chips, emote, title, message,
/// at }`).
public struct Gift: Equatable, Sendable {
  public let id: String
  /// The chips it gave; 0 for none.
  public let chips: Int
  /// The emote it gave (a catalog id), or nil.
  public let emote: String?
  public let title: String
  public let message: String
  /// When it was received (ms).
  public let at: Double

  public init(id: String, chips: Int = 0, emote: String? = nil, title: String = "", message: String = "", at: Double = 0) {
    self.id = id
    self.chips = chips
    self.emote = emote
    self.title = title
    self.message = message
    self.at = at
  }

  /// backend/api/gifts.mjs GIFT_ID: a slug of `a-z`, `0-9` and `-`, at most 24.
  public static func isId(_ s: String) -> Bool {
    guard (1...24).contains(s.count), let first = s.unicodeScalars.first else { return false }
    let slug = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
    let start = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789")
    return start.contains(first) && s.unicodeScalars.allSatisfy { slug.contains($0) }
  }

  /// A gift the card can show (the web's giftsOf): kind "gift", an id, and chips or an
  /// emote to show. Anything else is left out.
  static func read(_ node: JSONNode) -> Gift? {
    guard node.kind == .object, node["kind"]?.string == "gift", let id = node["id"]?.string, isId(id) else {
      return nil
    }
    let chips = max(0, node["chips"]?.int ?? 0)
    let emote = node["emote"]?.string.flatMap { $0.isEmpty ? nil : $0 }
    guard chips > 0 || emote != nil else { return nil }
    return Gift(
      id: id, chips: chips, emote: emote, title: node["title"]?.string ?? "", message: node["message"]?.string ?? "",
      at: node["at"]?.double ?? 0)
  }
}

/// `GET account/news` and `POST account/news/seen`: `{ news, balance }`.
public struct GiftNews: Equatable, Sendable {
  /// The gifts not yet seen, oldest first.
  public let gifts: [Gift]
  /// The chips after them, nil where the answer has none.
  public let balance: Int?

  public init(gifts: [Gift], balance: Int? = nil) {
    self.gifts = gifts
    self.balance = balance
  }

  static func read(_ node: JSONNode) -> GiftNews? {
    guard node.kind == .object else { return nil }
    return GiftNews(gifts: (node["news"]?.items ?? []).compactMap(Gift.read), balance: node["balance"]?.int)
  }
}

/// The calls, through the account's door (`AccountAPI.send`). Never a kept answer: a
/// gift seen on another device must not show again from a copy.
public struct NewsCalls: Sendable {
  public typealias Send = WatchCalls.Send
  private let send: Send
  public init(send: @escaping Send) { self.send = send }

  /// `GET account/news` (pays any gift due first); nil signed out, or while badges (and so
  /// chips and gifts) are off on the server.
  public func mine() async throws -> GiftNews? {
    do {
      guard let news = GiftNews.read(try await send("account/news", "GET", nil)) else {
        throw PitchError("unexpected-reply")
      }
      return news
    } catch let error as PitchError where ["signed-out", "badges-off"].contains(error.code) {
      return nil
    }
  }

  /// `POST account/news/seen { ids }` (at most 50): those gifts seen on every device. The
  /// answer is the GET's.
  @discardableResult public func seen(_ ids: [String]) async throws -> GiftNews? {
    let ids = Array(ids.filter(Gift.isId).prefix(50))
    guard !ids.isEmpty else { return nil }
    return GiftNews.read(try await send("account/news/seen", "POST", .object([("ids", .array(ids.map(JS.string)))])))
  }
}

/// When the home asks `account/news` (the web's offerGifts, web 3.2.70): as it opens and
/// when the player comes back to it, at most every five minutes an account, and never while
/// an ask is out or a card waits or shows. An ask that failed, or an emote the catalog could
/// not show yet, lets the next return ask.
public struct GiftAsks: Equatable, Sendable {
  /// The least time between two asks for one account.
  public static let again: TimeInterval = 300

  /// The account last asked for, and when.
  private var asked: (id: String, at: Date)?
  /// The account being asked for, or whose card waits or shows.
  private var busy: String?

  public init() {}

  public static func == (a: GiftAsks, b: GiftAsks) -> Bool {
    a.asked?.id == b.asked?.id && a.asked?.at == b.asked?.at && a.busy == b.busy
  }

  /// True when this account may ask now, and then the ask is out.
  public mutating func start(_ id: String, now: Date = Date()) -> Bool {
    guard busy != id else { return false }
    // a clock set back asks again rather than waiting for it
    if let asked, asked.id == id, now >= asked.at, now.timeIntervalSince(asked.at) < Self.again { return false }
    busy = id
    asked = (id, now)
    return true
  }

  /// No ask is out for this account and no card of its gifts waits or shows. `retry`: the
  /// next return may ask at once.
  public mutating func done(_ id: String, retry: Bool = false) {
    if busy == id { busy = nil }
    if retry { self.retry(id) }
  }

  /// The next ask need not wait out the five minutes (a card may still show).
  public mutating func retry(_ id: String) {
    if asked?.id == id { asked = nil }
  }
}

/// What the gift card shows (the web's giftView): one gift with an emote the catalog
/// knows is the emote card, one gift otherwise the chips card, more the list.
public struct GiftView: Equatable, Sendable {
  public enum Kind: Equatable, Sendable { case chips, emote, several }
  /// The go button: the Shop, the Locker with the emote shown, or GOT IT where neither
  /// is there.
  public enum Go: Equatable, Sendable { case shop, locker, ok }

  public struct Item: Equatable, Sendable {
    public let id: String
    public let chips: Int
    /// The emote's catalog id, only when the catalog knows it.
    public let emote: String?
    public let title: String
    public let message: String
  }

  public let kind: Kind
  public let items: [Item]
  public let go: Go
  /// Every id the card shows: LATER, the go button and a tap on the dim mark them seen.
  public var ids: [String] { items.map(\.id) }
  /// The balance shows wherever chips came.
  public var chips: Bool { items.contains { $0.chips > 0 } }
  /// More than one gift: the band says "Gifts".
  public var many: Bool { items.count > 1 }

  /// `known` says whether the emote catalog has an id, nil while no catalog is in; `locker`
  /// whether the Locker (and its Shop) is there. A gift whose emote cannot be shown (no
  /// catalog, or one that does not know it and no chips to show in its place) is held back:
  /// not on the card nor in `ids`, so never marked seen before the player saw it. Nil when
  /// none is left.
  public static func of(_ gifts: [Gift], known: ((String) -> Bool)?, locker: Bool) -> GiftView? {
    let items = gifts.compactMap { g -> Item? in
      let emote = g.emote.flatMap { known?($0) == true ? $0 : nil }
      if g.emote != nil, emote == nil, known == nil || g.chips <= 0 { return nil }
      return Item(id: g.id, chips: max(0, g.chips), emote: emote, title: g.title, message: g.message)
    }
    guard let first = items.first else { return nil }
    let kind: Kind = items.count > 1 ? .several : first.emote != nil ? .emote : .chips
    // an emote gift sends the player to see it in the Locker: every player starts with the
    // eight favorites the Locker allows, so starring it would do nothing for most
    let go: Go = !locker ? .ok : kind == .emote ? .locker : .shop
    return GiftView(kind: kind, items: items, go: go)
  }
}

/// The words (the web's GIFT_TEXT in src/ui/look/gift.jsx). A gift's title and message are
/// the server's.
public enum GiftWords {
  public static var band: String { gameText("A GIFT FROM THROWING WOOD") }
  public static var bandMany: String { gameText("GIFTS FROM THROWING WOOD") }
  /// "+1,000 chips", "+1 chip".
  public static func chips(_ n: Int) -> String { n == 1 ? gameText("+1 chip") : gameText("+\(ChipsWords.count(n)) chips") }
  public static var newEmote: String { gameText("A new emote") }
  public static var several: String { gameText("While you were away") }
  public static var yourChips: String { gameText("YOUR CHIPS") }
  public static var later: String { gameText("LATER") }
  public static var shop: String { gameText("OPEN THE SHOP") }
  public static var locker: String { gameText("SEE IT IN THE LOCKER") }
  public static var ok: String { gameText("GOT IT") }

  public static func go(_ go: GiftView.Go) -> String {
    switch go {
    case .shop: shop
    case .locker: locker
    case .ok: ok
    }
  }

  /// The one emote's headline: the gift's own title, "A new emote" without one.
  public static func headline(_ item: GiftView.Item) -> String { item.title.isEmpty ? newEmote : item.title }

  /// An emote's tier chip: "Flag" for a flag, else its tier's name.
  public static func tier(_ e: Emote?) -> String? {
    guard let e else { return nil }
    if e.flag { return gameText("Flag") }
    return e.tier.flatMap { EmoteWords.tiers[$0] }
  }

  /// A row of the list, muted: its title and message.
  public static func note(_ item: GiftView.Item) -> String {
    [item.title, item.message].filter { !$0.isEmpty }.joined(separator: ". ")
  }

  /// The balance row, spoken: "Your chips, 1,240".
  public static func balanceSpoken(_ n: Int) -> String { gameText("Your chips, \(ChipsWords.count(n))") }
}
