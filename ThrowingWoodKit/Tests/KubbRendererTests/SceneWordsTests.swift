import Testing

@testable import KubbRenderer

/// Scene first (2.1.2): the picker's rows and words are the web's (src/ui/scene-tiles.js
/// `SCENE_INFO`, `SCENE_GROUPS`), and every scene the engine lists has them.
@Suite struct SceneWordsTests {
  @Test func everySceneHasItsWordsAndARow() {
    for e in SceneID.catalogue {
      #expect(SceneWords.info[e.id] != nil, "\(e.id) has no words")
      #expect(SceneWords.groups.contains { $0.id == e.group }, "\(e.id)'s group \(e.group)")
    }
  }

  @Test func theWordsAreTheWebs() {
    #expect(SceneWords.play("Snow") == "PLAY SNOW")
    #expect(SceneWords.plateLine("snow") == "Demanding · changes as you play")
    #expect(SceneWords.plateLine("day") == "Everyday · forgiving")
    #expect(SceneWords.plateLine("mars") == "Unreal · the hardest")
    #expect(
      SceneWords.line("snow", "Snow")
        == "Snow, Demanding. A pitch that is different at the end of the match from the start.")
    #expect(SceneWords.line("nowhere", "Nowhere") == "Nowhere")
    // the flat grid's line names the group in it (the web's `sceneLineFlat`)
    #expect(
      SceneWords.lineFlat("day", "Park")
        == "Park · Everyday. Forgiving and relaxed: a weekend pitch in the corner of the park.")
    #expect(
      SceneWords.lineFlat("snow", "Snow")
        == "Snow · Demanding. A pitch that is different at the end of the match from the start.")
    #expect(SceneWords.lineFlat("nowhere", "Nowhere") == "Nowhere")
    #expect(SceneWords.plateLine("nowhere") == nil)
  }

  @Test func eachRowHasThreeScenesInTheEnginesOrder() {
    for g in SceneWords.groups {
      #expect(SceneID.catalogue.filter { $0.group == g.id }.count == 3, "\(g.word)")
    }
  }
}
