import Foundation

/// The colours of the modes' places, from the web: Places.json, which scripts/vendor-places.sh
/// writes with a section per place. A place declares the colours it uses and reads its section;
/// a colour is `#rrggbb` there.
enum Places {
  struct Hex: Decodable {
    let rgb: Int
    init(from decoder: Decoder) throws {
      let text = try decoder.singleValueContainer().decode(String.self)
      guard text.count == 7, text.hasPrefix("#"), let n = Int(text.dropFirst(), radix: 16) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
      }
      rgb = n
    }
  }
  private struct File<Place: Decodable>: Decodable { let places: [String: Skip<Place>] }
  /// Only the section asked for has to read as this place.
  private struct Skip<Place: Decodable>: Decodable {
    let place: Result<Place, Error>
    init(from decoder: Decoder) throws { place = Result { try Place(from: decoder) } }
  }

  static func read<Place: Decodable>(_ name: String, as type: Place.Type = Place.self) throws -> Place {
    guard let url = Bundle.module.url(forResource: "Places", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
    guard let section = try JSONDecoder().decode(File<Place>.self, from: Data(contentsOf: url)).places[name] else {
      throw CocoaError(.coderValueNotFound)
    }
    return try section.place.get()
  }
}
