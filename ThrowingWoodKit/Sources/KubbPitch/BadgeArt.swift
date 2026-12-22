import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Observation

/// The badges' pictures from the site, kept on the device, so a badge redrawn there shows
/// in the apps with no release. The app's own copies (`Art.badge`) are what is drawn until
/// one is kept, and whenever none can be had.
///
/// - A picture is known by its path, the served list's `icon` filled in
///   (`BadgeList.iconPath`). `picture` gives the kept copy at once, before any ask.
/// - `ask` asks the site for a picture being shown, at most once a day, with the kept
///   copy's ETag (`If-None-Match`); a 304 keeps it. An ask with no answer at all (offline)
///   may go again after half an hour. Views of one picture share one ask.
/// - Only a 200 with a whole, square image of at most 1 MB is kept, and swapped in for
///   every view of that picture. Anything else leaves what is drawn.
/// - A new build of the app drops the kept copies: its own may be newer.
/// - The copies are bounded (`maxDisk`); the ones shown longest ago go first.
@MainActor public final class BadgeArt {
  /// The site's answer to one ask.
  public struct Answer: Sendable {
    public let status: Int
    public let tag: String?
    public let data: Data
    public init(status: Int, tag: String?, data: Data) {
      self.status = status
      self.tag = tag
      self.data = data
    }
  }
  /// A GET of an address, with the kept copy's ETag; throws when no answer came.
  public typealias Fetch = @Sendable (URL, String?) async throws -> Answer

  /// One picture as the site last gave it, observed by the views that draw it.
  @MainActor @Observable public final class Picture {
    /// Nil until a copy is had: the view draws the app's own.
    public fileprivate(set) var image: CGImage?
  }

  /// The app's, one for every screen.
  public static let shared = BadgeArt()

  /// The site's own cache time for a picture.
  nonisolated public static let every: TimeInterval = 24 * 60 * 60
  /// After an ask that no answer came to.
  nonisolated public static let retry: TimeInterval = 30 * 60
  nonisolated public static let maxBytes = 1 << 20
  nonisolated public static let maxDisk = 16 << 20
  /// The most pixels across a picture may be (the largest served is 512).
  nonisolated static let maxPixels = 1024

  /// What is known of one path. `file` and `tag` only while a copy is kept.
  private struct Entry: Codable {
    var file: String?
    var tag: String?
    var bytes = 0
    /// When it was last asked for, and when it may be again.
    var asked: Double = 0
    var next: Double = 0
    /// When it was last drawn, by launch.
    var used: Double = 0
  }
  private struct Index: Codable {
    var app: String
    var entries: [String: Entry]
  }

  private let site: () -> URL
  private let folder: URL
  private let app: String
  private let disk: Int
  private let fetch: Fetch
  private let now: () -> Date
  private var entries: [String: Entry] = [:]
  private var pictures: [String: Picture] = [:]
  private var asking: [String: Task<Void, Never>] = [:]

  /// `app`: the running build, whose change drops the kept copies.
  public init(
    site: @escaping () -> URL = { PitchEndpoints.site }, folder: URL = BadgeArt.keptFolder,
    app: String = BadgeArt.build, disk: Int = BadgeArt.maxDisk, fetch: @escaping Fetch = BadgeArt.plainGet,
    now: @escaping () -> Date = Date.init
  ) {
    self.site = site
    self.folder = folder
    self.app = app
    self.disk = disk
    self.fetch = fetch
    self.now = now
    open()
  }

  /// Where the copies are kept: Application Support, out of the backup; Caches on the
  /// Apple TV, which lets an app keep files nowhere else.
  nonisolated public static var keptFolder: URL {
    #if os(tvOS)
      let base = URL.cachesDirectory
    #else
      let base = URL.applicationSupportDirectory
    #endif
    return base.appending(path: "badge-art", directoryHint: .isDirectory)
  }

  /// "3.3.0 (214)": two builds of one version may carry different art.
  nonisolated public static var build: String {
    let info = Bundle.main.infoDictionary
    return "\(info?["CFBundleShortVersionString"] as? String ?? "0") (\(info?["CFBundleVersion"] as? String ?? "0"))"
  }

  /// The picture at `path`, its kept copy (if any) in it already.
  public func picture(_ path: String) -> Picture {
    if let hit = pictures[path] { return hit }
    let picture = Picture()
    pictures[path] = picture
    guard var entry = entries[path], let file = entry.file else { return picture }
    if let data = try? Data(contentsOf: folder.appending(path: file)), let image = Self.image(data) {
      picture.image = image
      entry.used = now().timeIntervalSince1970
      entries[path] = entry
    } else {
      // gone or spoiled: as if never had, and asked for whole
      try? FileManager.default.removeItem(at: folder.appending(path: file))
      entries[path] = nil
    }
    return picture
  }

  /// Asks the site for the picture at `path`, being shown now, when it is time to.
  public func ask(_ path: String) async {
    if let running = asking[path] { return await running.value }
    // the kept copy first: a spoiled one must not send its tag
    let picture = picture(path)
    let t = now().timeIntervalSince1970
    // a clock set back asks again
    if let entry = entries[path], t < entry.next, t >= entry.asked { return }
    guard let url = URL(string: path, relativeTo: site()) else { return }
    // on its own, so a view that goes does not stop it for the others
    let task = Task {
      await take(path, url, picture)
      asking[path] = nil
    }
    asking[path] = task
    await task.value
  }

  private func take(_ path: String, _ url: URL, _ picture: Picture) async {
    let tag = entries[path]?.tag
    let answer = try? await fetch(url, tag)
    let t = now().timeIntervalSince1970
    var entry = entries[path] ?? Entry()
    entry.asked = t
    entry.next = t + (answer == nil ? Self.retry : Self.every)
    entry.used = t
    entries[path] = entry
    var old: String?
    if let answer, answer.status == 200, answer.data.count <= Self.maxBytes,
      let image = await Task.detached(priority: .utility, operation: { Self.image(answer.data) }).value
    {
      old = keep(path, answer)
      picture.image = image
    }
    let gone = bound(keeping: path) + [old].compactMap { $0 }
    save()
    // after the index, which never names a file that is not there
    for file in gone { try? FileManager.default.removeItem(at: folder.appending(path: file)) }
  }

  // MARK: On the device

  /// Writes a good answer's copy; the file it takes the place of, if any.
  private func keep(_ path: String, _ answer: Answer) -> String? {
    var entry = entries[path] ?? Entry()
    let old = entry.file
    // named by its bytes too, so an ETag is never kept for another picture's
    let file = "\(Self.hash(Data(path.utf8)))-\(Self.hash(answer.data)).png"
    makeFolder()
    let written = (try? answer.data.write(to: folder.appending(path: file), options: .atomic)) != nil
    entry.file = written ? file : nil
    entry.tag = written ? answer.tag.flatMap { $0.isEmpty ? nil : $0 } : nil
    entry.bytes = written ? answer.data.count : 0
    entries[path] = entry
    return old == entry.file ? nil : old
  }

  /// Lets go of the copies shown longest ago until the rest fit; their files. What was
  /// asked stays known, so one let go is not asked for again the same day.
  private func bound(keeping path: String) -> [String] {
    var total = entries.values.reduce(0) { $0 + $1.bytes }
    var gone: [String] = []
    for (key, entry) in entries.filter({ $0.value.file != nil && $0.key != path }).sorted(by: { $0.value.used < $1.value.used }) {
      guard total > disk else { break }
      total -= entry.bytes
      if let file = entry.file { gone.append(file) }
      entries[key]?.file = nil
      entries[key]?.tag = nil
      entries[key]?.bytes = 0
    }
    return gone
  }

  private var indexFile: URL { folder.appending(path: "index.json") }

  private func open() {
    let fm = FileManager.default
    guard let data = try? Data(contentsOf: indexFile), let index = try? JSONDecoder().decode(Index.self, from: data),
      index.app == app
    else {
      try? fm.removeItem(at: folder)
      return
    }
    entries = index.entries
    // a file written just before the app was stopped, that the index never came to name
    let named = Set(entries.values.compactMap(\.file) + [indexFile.lastPathComponent])
    for name in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where !named.contains(name) {
      try? fm.removeItem(at: folder.appending(path: name))
    }
  }

  private func save() {
    let t = now().timeIntervalSince1970
    // nothing kept and free to be asked for again: nothing to remember
    entries = entries.filter { $0.value.file != nil || $0.value.next > t }
    makeFolder()
    guard let data = try? JSONEncoder().encode(Index(app: app, entries: entries)) else { return }
    try? data.write(to: indexFile, options: .atomic)
  }

  private func makeFolder() {
    guard !FileManager.default.fileExists(atPath: folder.path) else { return }
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var dir = folder
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? dir.setResourceValues(values)
  }

  nonisolated private static func hash(_ data: Data) -> String {
    SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
  }

  /// A PNG's closing chunk, IEND with its checksum.
  nonisolated private static let end = Data([0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82])

  /// The image in `data`, decoded: a whole PNG (ImageIO draws one cut short, and says it is
  /// complete), square (every badge is; another shape would be stretched) and no larger
  /// than a badge could be. Nil for anything else.
  nonisolated static func image(_ data: Data) -> CGImage? {
    guard data.suffix(end.count) == end, let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
      CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
      let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = about[kCGImagePropertyPixelWidth] as? Int, let height = about[kCGImagePropertyPixelHeight] as? Int,
      width == height, (1...maxPixels).contains(width)
    else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
  }

  /// The app's GET: as plain as the site's other files (`UpdateCheck.plain`), in one
  /// session, so a board of badges shares its connection.
  public static let plainGet: Fetch = { url, tag in
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    if let tag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return Answer(status: http.statusCode, tag: http.value(forHTTPHeaderField: "ETag"), data: data)
  }
  nonisolated private static let session = URLSession(configuration: UpdateCheck.plain)
}
