# The pictures for 4.0

What each App Store and website picture shows, for Jamie to choose from and caption.
Nothing here is chosen, taken for good or uploaded. The set tells one story: four games,
a new throw, friends to play with, and emotes and badges to earn.

- **Captions are Jamie's.** The column is empty on purpose. "The fact" is what the
  picture shows, to write from.
- **Gameplay first** (Jamie, 2026-11-22: "highlight some of the different scenes in the
  screenshots. no scoresheet -- show gameplay"). The pictures marked **not play** are Home,
  the Locker and the badges: they carry the new modes and the emotes, and they break that
  rule, so each is an offer to say yes or no to.
- **Invented names only**: Brave Birch, the bots, Pine Otter's account, Kelp Cove's players.
- Take them last, when the screens have stopped changing.

## iPhone and iPad

Up to 10 each. iPhone 1320 × 2868, iPad 2064 × 2752, both upright. In this order the first
three, which is what a search result shows, are the throw, the four games and Baseball.

| # | Mode | Scene | Moment | The fact | From | Caption |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Kubb | Park | POWER is lit, the hand on its way to the white mark | The new throw: THROW, POWER at the white mark, RELEASE at the gold one | `park-power` | |
| 2 | Home (**not play**) | Kubb's | All four games on Home | Four games, no account needed to start | `home` | |
| 3 | Baseball | Ballpark | A baton takes a baseline kubb, 1 RUN | Six to nine innings; a baseline kubb is a run | `baseball-run` | |
| 4 | Speed: King Race | Speedway | POWER is lit, two kubbs left, the clock running | A race to the king, against a bot or a friend | `race-power` | |
| 5 | Speed: Kubb 99 | Speedway | POWER is lit, 8/8 still in | Eight in, seven of them bots; the last one standing wins | `many-power` | |
| 6 | Power (Beta) | The Forge | The Bomb Baton lands among the field kubbs | Kubbs earn power and power buys moves; chips cannot buy them. The game's own screen has no Beta label, only Home does, so the caption has to say it | `power-bomb` | |
| 7 | Kubb | Beach | Two field kubbs falling | Nine scenes, each with its own ground, kubbs and sound | `double-beach` | |
| 8 | Kubb | Kelp Cove's lobby | Friends in both teams, a bot in a seat | Friends join by link from an iPhone, iPad, Mac or a browser | `LobbyTests`, see below | |
| 9 | Locker (**not play**) | | The emotes you own, and the Shop's | Emotes to play in a match, bought with chips the game pays | `locker` | |
| 10 | Kubb | Techno | Three field kubbs falling | The look that differs most from the Park | `double-neon` | |

Spares, for swapping in: `badges` (**not play**), `double-mars`, `double-snow`, `double-night`
(Camping), `double-court`, `double-tournament`, `double-bw`, `double-day`, `power-shop` (the
moves and their prices), `power-power`, `baseball-power`, `race-run`, `many-run`.

What a picture cannot show today: the Bomb has no blast on screen, the kubbs only topple; a
race shows where a baton landed, not its flight; and Kubb 99's sent kubbs have not come yet
at the moment kept.

## Mac

1 to 10 at 2880 × 1800. The Mac's first release on the store is 4.0, so its set also has to
say what the app is.

| # | Mode | Scene | Moment | The fact | From | Caption |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Kubb | Park | POWER is lit | The whole game on a Mac, by mouse, trackpad or keyboard | `park-power` | |
| 2 | Home (**not play**) | Kubb's | All four games | Four games | `home` | |
| 3 | Baseball | Ballpark | 1 RUN, the scoreboard in view | As on the iPhone | `baseball-run` | |
| 4 | Speed: Kubb 99 | Speedway | Your pitch, the rivals' beside it | Eight in, seven of them bots | `many` | |
| 5 | Power (Beta) | The Forge | The Bomb Baton lands | As on the iPhone, Beta in the caption | `power-bomb` | |
| 6 | Speed: King Race | Speedway | Your pitch and the bot's | As on the iPhone | `race` | |
| 7 | Kubb | Beach | A double | Nine scenes | `double-beach` | |
| 8 | Kubb | Mars | A double | Nine scenes | `double-mars` | |

## Apple TV

1 to 10 at 3840 × 2160. The TV plays every game at home with its remote and shows a shared
pitch the others throw on from their phones. It has no Locker, sends no emotes and hosts no
mode games.

Pictures 3 and 4 cannot be made yet (2026-12-24): in Speed Kubb the focus stays on the Menu
button, so the remote's Select starts no throw. `StorePicturesTVTests` fails on both until it does.

| # | Mode | Scene | Moment | The fact | From | Caption |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Kubb | Park | A friend's throw over the broadcast view | Friends throw on their phones, the TV shows the match | `CrossplayTests`, see below | |
| 2 | Baseball | Ballpark | POWER is lit | Play with the Siri Remote alone | `baseball-power` | |
| 3 | Speed: King Race | Speedway | POWER is lit | As on the iPhone | `race-power` | |
| 4 | Speed: Kubb 99 | Speedway | POWER is lit | As on the iPhone | `many-power` | |
| 5 | Power (Beta) | The Forge | POWER is lit | As on the iPhone, Beta in the caption | `power-power` | |
| 6 | The start (**not play**) | Attract | The pitches to pick and the games | What the TV opens on | `home` | |

## The website

Two of these show a throw the game no longer has. They are the web repository's to change
(`public/landing/`, `src/site/landing.mjs`).

| File | Size | Now | For 4.0 |
| --- | --- | --- | --- |
| `app-throw` | 860 × 1864 | The new throw, in practice | keep, or iPhone 1 for a match |
| `app-home` | 860 × 1864 | Home with one game | iPhone 2 |
| `ios-aim` | 603 × 1311 | WIND BACK, a control since removed; its alt text says so too | iPhone 1 or 3 |
| `ios-flight` | 603 × 1311 | A flight from the same old version | iPhone 4 |
| `web-throw` | 1280 × 768 | The new throw in the browser, on the press page | keep |
| `park` | 2400 × 1350 | The Park as a backdrop | keep, no control in it |
| `scene-*` | 1280 × 800 | Nine scenes | keep, no control in them |
| none yet | | Nothing shows a mode | one picture each for Baseball, Speed and Power |

## Making them

```sh
tools/store-pictures.sh ../throwingwood-web iphone <UDID>
tools/store-pictures.sh ../throwingwood-web ipad <UDID>
tools/store-pictures.sh ../throwingwood-web tv <UDID>
tools/store-pictures.sh ../throwingwood-web mac -
```

`tools/store-scenes.mjs` first plays a match in each mode with the engine this app carries, up
to the moment wanted, and keeps it as the app keeps its own. The app then carries that match on,
and `StorePicturesTests` (iPhone, iPad), `StorePicturesTVTests` or `tools/store-mac.py` throws
and takes many frames of it, into `build/store-pictures/<device>/`. Pick the frame there; copy
it to `docs/store/` as `<device>-<number>-<name>.png` only once chosen. The seeds are fixed, so
the throws the computer makes (`*-run`, `power-bomb`, `double-*`) are the same each time.

- The simulator must be on before the script runs; shut it down after. The devices: iPhone 17
  Pro Max, iPad Pro 13-inch (M5), Apple TV 4K (4th generation).
- The script stops if fewer tests passed than the file has: a run once passed with one of them.
- The web checkout needs `node_modules`, and a built site (`node tools/build.mjs`) for the
  emotes' art.
- The Mac's run opens windows, so do it when nobody is using that Mac. It gives the app a home
  folder of its own, so the Mac's real matches and account are not touched.
- The pictures with friends need a local pitch server (docs/ONLINE.md): iPhone 8 is
  `LobbyTests` with `LOBBY_REVIEW`, Apple TV 1 is `CrossplayTests`. This script does not make them.
- Upload is Jamie's word each time.
