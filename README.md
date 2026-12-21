# Throwing Wood for Apple platforms

Kubb: Throwing Wood for iPhone. Kubb is the Swedish lawn game of throwing
wooden batons at wooden blocks. Throwing Wood began on the Playdate and plays
in a browser at [throwingwood.com](https://throwingwood.com); this is the
iPhone version, which plays on an iPad too: the same game on a bigger screen.

The Mac App Store build uses the same game and online account on a desktop layout.
Select `ThrowingWoodMac` and My Mac (Mac Catalyst) in Xcode, or run
`scripts/mac-build.sh --smoke` for a loopback sign-in and throw check.
[Mac builds and controls](docs/DISTRIBUTION.md#mac-app-store).

Two more apps share this package, each with its own Xcode scheme: the Apple Vision Pro
app (`ThrowingWoodVision`), a full solo game against the computer with practice and a set
and position inspector, and no online play, frozen since 2026-12-21 with no further builds
([Throwing Wood on Apple Vision Pro](docs/VISIONOS.md));
and the Apple TV app (`ThrowingWoodTV`), which shows a pitch while the players throw on
their phones, and plays practice and matches against the computer with the Siri Remote or
a game controller ([Throwing Wood on Apple TV](docs/TVOS.md)).

## What's here

Choose **Play online**, **Practice** or **Play the computer**. In practice, pick a scene and tap
a kubb, or drag anywhere to move the circle onto it. To throw, pull down for distance,
let go to start the swing, and tap as it crosses the solid mark. The solo match adds the full turn order,
plan and stance controls, raising, punishment placement and the computer's throws.
At the end, open the Planet Kubb Notation score sheet or start a rematch.
An interrupted solo match resumes on this device. Online, share a pitch link or join
by link or code. Pick a team or watch from the same lobby as friends playing on the web.

Wood knocks on impact and
the king rings when it falls. Sound follows the silent switch and mixes with
other audio. Sound and haptics have independent switches in Settings, reached
from home and from the match and practice menus. Both start on. [Sound and haptics](docs/FEEL.md).

[Online pitches](docs/ONLINE.md) · [How the match works](docs/MATCH.md) · [iPhone and iPad review pictures](docs/RENDER.md)

- `ThrowingWoodKit/` is a Swift package. `KubbEngine` runs the game engine,
  a tagged release of [kubb-engine](https://github.com/jthingelstad/kubb-engine)
  (the same Lua the Playdate and web versions run), in Lua 5.4, with musl's
  math library compiled in so every result matches the web's WebAssembly
  engine to the last bit. Its tests play the engine's golden matches and
  check every hash against the engine's own corpus.
- `KubbRenderer` draws the pitch with Core Graphics and plays the engine’s recordings.
  [Renderer contract, frame timings and review pictures](docs/RENDER.md).
- `KubbPitch` in that package is the Foundation WebSocket client and native
  pitch controller. Its contract and local cross-play checks are in
  [docs/ROOMS-CLIENT.md](docs/ROOMS-CLIENT.md).
- `ThrowingWood/` is the SwiftUI app (iOS 26, iPhone and iPad).
- `scripts/` vendors the engine and the C sources, checks the C never calls
  Apple's libm, stamps the version, draws the app icons, watches a stalled test
  run, and uploads to TestFlight.

## The engine

The release the app runs is `TAG` in `scripts/vendor-engine.sh`. To move to
another, change it, run `scripts/vendor-engine.sh sync` (it reads the
kubb-engine checkout beside this one, at that tag), then run the tests.

## Building

Xcode 26. Open `ThrowingWood.xcodeproj`, or run the tests headless:

```sh
swift test --package-path ThrowingWoodKit
```

To sign a device build, put `DEVELOPMENT_TEAM = <team id>` in
`Config/Signing.local.xcconfig` (ignored by git).

## Licenses

The app is MIT (`LICENSE`). Lua is MIT (`ThrowingWoodKit/Sources/CLua/LICENSE`)
and musl is MIT (`ThrowingWoodKit/Sources/CMusl/COPYRIGHT`); each has a
`NOTICE.md` saying what was taken and how it was changed.

The display face is Londrina Solid Black, distributed under the [SIL Open Font License](ThrowingWood/Fonts/OFL-LondrinaSolid.txt). The text face is Inter (its variable Latin subset, as the website serves it, made a TrueType file), under the [SIL Open Font License](ThrowingWood/Fonts/OFL-Inter.txt).
