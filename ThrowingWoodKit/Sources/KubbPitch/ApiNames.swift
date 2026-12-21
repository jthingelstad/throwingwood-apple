/// The names this app gives the api (the web's backend/api/API.md), in one place so
/// ApiContractTests can hold them to the web's contract (`api` in contract/words.json):
/// the push `platform` a device registers with ("Devices"), and the `client` a shared
/// match or a pitch's report names, one of the api's fronts. Error reports name their own
/// app (`ApplePlatform`: ios, tvos or visionos), also one of the fronts.
public enum ApiNames {
  /// `PUT account/device`'s `platform`: APNs, from an iPhone or iPad.
  public static let pushPlatform = "ios"
  /// The `client` of a shared match and of a pitch's report.
  public static let client = "ios"
}
