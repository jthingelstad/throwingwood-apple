// swift-tools-version: 6.0
import PackageDescription

// Flags that keep the engine's floating point the same as the web's
// WebAssembly build (wasmoon: Lua 5.4 and musl's libm, compiled for wasm):
// no fused multiply-add (wasm has none), and no compiler built-ins standing
// in for the library's sin, pow, floor and the rest.
let exactFloatingPoint = ["-ffp-contract=off", "-fno-builtin"]

// The engine's C is optimised in every build, debug too: a debug build's -O0 Lua plays the
// golden corpus about three times slower, and two carried engines' corpora then outrun CI's
// time. Optimisation keeps every result: exactFloatingPoint forbids contraction and builtins,
// and the release build (kit-optimized) and the app have always played the corpus at -O.
let optimisedC = ["-O2"]

// Textual headers, not prebuilt modules: a module of Apple's math.h would be
// built without the twm_ names (CMusl/include/twm_names.h) and declare the
// system's sin in place of musl's.
let textualHeaders = ["-fno-modules"]

let package = Package(
  name: "ThrowingWoodKit",
  defaultLocalization: "en",
  platforms: [.iOS("26.0"), .macOS("15.0"), .tvOS("26.0")],
  products: [
    .library(name: "KubbEngine", targets: ["KubbEngine"]),
    .library(name: "KubbRenderer", targets: ["KubbRenderer"]),
    .library(name: "KubbPitch", targets: ["KubbPitch"]),
    .executable(name: "make-app-icons", targets: ["MakeAppIcons"]),
  ],
  targets: [
    // musl 1.2.5's portable C maths (src/math, not the arch assembly), only
    // the double functions Lua uses. Compiled against musl's own headers and
    // nothing else (-nostdinc), with every symbol renamed twm_* by
    // include/twm_names.h so none of it stands in for Apple's libm elsewhere
    // in the app, and config/twm_musl.h keeps even an unoptimized build off
    // Apple's libm. See NOTICE.md; scripts/check-libm.sh proves it.
    .target(
      name: "CMusl",
      exclude: ["NOTICE.md", "COPYRIGHT"],
      cSettings: [
        .headerSearchPath("musl/arch/aarch64"),
        .headerSearchPath("musl/arch/generic"),
        .headerSearchPath("musl/src/include"),
        .headerSearchPath("musl/src/internal"),
        .headerSearchPath("musl/include"),
        .headerSearchPath("config"),
        .unsafeFlags(
          ["-nostdinc", "-std=c99", "-U__FP_FAST_FMA", "-include", "twm_musl.h", "-w"]
            + exactFloatingPoint + textualHeaders + optimisedC),
      ]
    ),
    // Lua 5.4 at the commit wasmoon 1.16 ships, unedited; config/twl_config.h
    // points its maths at CMusl and fills in what iOS lacks. See NOTICE.md.
    .target(
      name: "CLua",
      dependencies: ["CMusl"],
      exclude: ["NOTICE.md", "LICENSE"],
      cSettings: [
        .define("LUA_USE_POSIX"),
        .headerSearchPath("config"),
        .unsafeFlags(["-include", "twl_config.h", "-w"] + exactFloatingPoint + textualHeaders + optimisedC),
      ]
    ),
    // The newest engine's physics in C (native/, vendored with it by scripts/vendor-engine.sh),
    // made from its Lua and built with Lua's own flags and maths, so every sum comes out the
    // same (docs/ENGINES.md "The physics in C").
    .target(
      name: "CKubbPhysics",
      dependencies: ["CLua", "CMusl"],
      cSettings: [
        .headerSearchPath("../CLua/config"),
        .unsafeFlags(
          ["-std=gnu11", "-fno-strict-aliasing", "-include", "twl_config.h", "-w"]
            + exactFloatingPoint + textualHeaders + optimisedC),
      ]
    ),
    // The game engine: a kubb-engine release (Engine/, vendored byte for
    // byte by scripts/vendor-engine.sh) behind kubbCall, and, while OLDER in that
    // script names it, the previous release's in Engines/: copy Engines as a resource
    // here then (docs/ENGINES.md; the script's check holds the two together).
    .target(name: "KubbEngine", dependencies: ["CLua", "CKubbPhysics"], resources: [.copy("Engine")]),
    .target(name: "KubbRenderer", dependencies: ["KubbEngine", "KubbPitch"],
      resources: [.copy("Sounds"), .copy("Art"), .copy("PowerArt"), .copy("Opening.png"), .copy("Places.json"), .copy("About.json"), .process("Localization")]),
    // The app's icons from the renderer's own king (scripts/make-app-icons.sh).
    .executableTarget(name: "MakeAppIcons", dependencies: ["KubbRenderer"]),
    .testTarget(name: "KubbRendererTests", dependencies: ["KubbRenderer"], resources: [.copy("Fixtures")]),
    .target(name: "KubbPitch", dependencies: ["KubbEngine"], resources: [.process("Screens")]),
    .testTarget(
      name: "KubbPitchTests", dependencies: ["KubbPitch"], resources: [.copy("Fixtures")]),
    // kubb-engine's golden matches, played here and compared hash by hash
    // with its corpus from the reference platform (Fixtures/golden/).
    .testTarget(
      name: "KubbEngineTests", dependencies: ["KubbEngine"], resources: [.copy("Fixtures")]),
  ]
)
