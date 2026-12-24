#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  import Foundation
  import KubbPitch

  /// PICK_REVIEW (simulator only): Pick a pitch's list from invented pitches, the Pitches
  /// board's rows, in place of the api. `list` the signed-in list, `following` one filter,
  /// `empty` nothing found; `more` the list under MORE's card, `scene` and `near` with
  /// that filter of the card's picked. Every name here is invented.
  enum PickReview {
    /// The review set's home picture (`MATCH_REVIEW=home`) is the signed-in list too.
    static var mode: String? {
      let env = ProcessInfo.processInfo.environment
      return env["PICK_REVIEW"] ?? (env["MATCH_REVIEW"] == "home" ? "list" : nil)
    }
    static var page: ((PitchListQuery) -> PitchListPage)? {
      guard let mode else { return nil }
      return { query in
        let now = Date().timeIntervalSince1970 * 1000
        let day = 86_400_000.0
        let all = """
          [
           {"code":"fr2stkxa","scene":"snow","name":"Frosty Lantern","players":2,"free":2,"state":"playing","score":{"A":2,"B":2},"games":18,"friends":[{"name":"Kai"},{"name":"Jo"}],"why":"friends","followed":true},
           {"code":"kpcv3eqa","scene":"beach","name":"Kelp Cove","pin":true,"players":1,"free":3,"friends":[{"name":"Sam"}],"why":"friends"},
           {"code":"cbhs4uwa","scene":"day","house":true,"level":"club","players":1,"free":1,"why":"house"},
           {"code":"rdds5uwa","scene":"mars","name":"Red Dust Club","mode":"open","players":1,"free":1,"why":"need"},
           {"code":"pm5pq9bj","scene":"day","tag":"#PM5PQ9BJ","last":\(now - 2 * day),"why":"played","played":true},
           {"code":"cpfn6uwa","scene":"tournament","name":"Cup Final","players":4,"free":0,"watchers":40,"state":"playing","score":{"A":5,"B":3},"games":63,"why":"busy"},
           {"code":"spmn7uwa","scene":"day","house":true,"level":"beginner","why":"house"}
          ]
          """
        let following = """
          [
           {"code":"fr2stkxa","scene":"snow","name":"Frosty Lantern","players":2,"free":2,"friends":[{"name":"Kai"},{"name":"Jo"}],"why":"friends","followed":true},
           {"code":"gymn8twa","scene":"court","name":"Gym Night","pin":true,"last":\(now - day),"why":"following","followed":true},
           {"code":"kpcf9uwa","scene":"camping","name":"Kelp & Coffee","last":\(now - 5 * day),"why":"following","followed":true}
          ]
          """
        let text: String
        switch (mode, query.filter) {
        case ("empty", _): text = "{\"pitches\":[]}"
        case (_, .following): text = "{\"pitches\":\(following),\"total\":3}"
        case (_, .all): text = "{\"pitches\":\(all),\"next\":\"2\"}"
        default: text = "{\"pitches\":\(all),\"total\":7}"
        }
        return (try? JSONNode.parse(text)).map(PitchListPage.read) ?? PitchListPage()
      }
    }
  }
#endif
