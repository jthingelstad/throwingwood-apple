import CryptoKit
import Foundation

/// The site's small files (`/versions.json`, `/look.json`, the badges, the hollers, the
/// names' words, the emotes' catalog and sound index), each kept on the device with the
/// ETag it came with. The next ask sends `If-None-Match`, and a 304 answers from the kept
/// copy, so an unchanged file costs a few hundred bytes (the web's service worker and the
/// browser's own cache do the same for the page).
///
/// Only a 200 with an ETag, no larger than `maxKept`, is kept; anything else is passed on
/// as before and keeps nothing. Every caller still reads and checks what it is given, so a
/// kept copy is never trusted further than a fresh one.
public struct KeptFetch: Sendable {
  public let folder: URL

  /// The app's, in Application Support (not backed up: the site has it all).
  public static let shared = KeptFetch(
    folder: URL.applicationSupportDirectory.appending(path: "site-files", directoryHint: .isDirectory))

  /// The largest file kept: the JSON, never the art (the emote store keeps that itself).
  public static let maxKept = 1 << 20

  public init(folder: URL) { self.folder = folder }

  /// The request for `url`: a plain GET, asking only for a change when a copy is kept.
  public func request(_ url: URL) -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    if let tag = kept(url)?.tag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
    return request
  }

  /// The file's bytes from the site's answer: a 200's body (kept with its ETag), or the
  /// kept copy for a 304. Throws for anything else, or for more than `maxBytes`.
  public func answer(_ url: URL, status: Int, tag: String?, data: Data, maxBytes: Int) throws -> Data {
    switch status {
    case 200:
      guard data.count <= maxBytes else { throw URLError(.badServerResponse) }
      if let tag, !tag.isEmpty, data.count <= Self.maxKept { keep(url, data, tag: tag) } else { forget(url) }
      return data
    case 304:
      guard let kept = kept(url), kept.body.count <= maxBytes else {
        forget(url)
        throw URLError(.badServerResponse)
      }
      return kept.body
    default:
      throw URLError(.badServerResponse)
    }
  }

  /// The copy kept for `url`: its body and ETag, or nil.
  func kept(_ url: URL) -> (body: Data, tag: String)? {
    let (body, tag) = files(url)
    guard let t = try? String(contentsOf: tag, encoding: .utf8), !t.isEmpty, let b = try? Data(contentsOf: body) else {
      return nil
    }
    return (b, t)
  }

  private func keep(_ url: URL, _ data: Data, tag: String) {
    let (body, tagFile) = files(url)
    let fm = FileManager.default
    try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    var dir = folder
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? dir.setResourceValues(values)
    // the tag goes after its body, so a tag is never kept for a body that is not
    try? fm.removeItem(at: tagFile)
    guard (try? data.write(to: body, options: .atomic)) != nil else { return }
    try? Data(tag.utf8).write(to: tagFile, options: .atomic)
  }

  private func forget(_ url: URL) {
    let (body, tag) = files(url)
    try? FileManager.default.removeItem(at: tag)
    try? FileManager.default.removeItem(at: body)
  }

  private func files(_ url: URL) -> (body: URL, tag: URL) {
    let name = SHA256.hash(data: Data(url.absoluteString.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    return (folder.appending(path: "\(name).body"), folder.appending(path: "\(name).etag"))
  }
}
