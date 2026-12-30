# Handoff: Vinyl

Vinyl is a macOS menu-bar app (~5,400 lines of Swift, no Xcode project, one
dependency: Sparkle for in-app updates) that paints a turntable on the
desktop and plays whatever the
Spotify or Apple Music desktop app is playing. The user-facing description
and build instructions are in `README.md`; this file is the part you need
before changing code.

## Start here

```sh
xcode-select --install     # once, if swiftc is missing
./build.sh --run           # compile, sign, launch
Tools/run.sh Tools/tests/main.swift
```

`Tools/run.sh` concatenates `Sources/*.swift` (minus `main.swift`) with a
chosen entry point and runs it through the Swift interpreter, because
`swift` only executes one file. Two consequences worth remembering: file-scope
`private` names share one file under the harness, so keep them unique, and a
cold interpreter run takes tens of seconds to compile while the real build
takes about fifteen. The harness links the same `Vendor/sparkle` checkout as
the real build, so run `./build.sh` once on a fresh clone to fetch it.

To see the scenes without playing anything, use `--demo --window`, or render
PNGs with `Tools/render/main.swift`.

## How it's put together

`PlayerController` owns one playback state and publishes it by notification.
`DesktopController` owns the windows and the single animation clock.
`SceneRenderer` turns a `SceneInput` into `ScenePieces` — images with
rectangles — and `SceneView` installs those as Core Animation layers. The
renderer never reaches back into the player or the settings, which is what
lets the render harness paint scenes from files.

| File | What lives there |
|---|---|
| `Player.swift` | AppleScript for both players, polling, transport, demo mode |
| `Artwork.swift`, `Lyrics.swift` | Cover art and LRCLIB lyrics, both disk-cached |
| `Desktop.swift` | Desktop-level windows, animation clock, coverage detection |
| `SceneView.swift`, `Controls.swift` | Layer tree, and the clickable transport |
| `Scenes.swift` | `SceneInput`, `ScenePieces`, caches, arm easing, finish |
| `Room.swift`, `TopDown.swift` | The three scenes and their layouts |
| `Objects.swift`, `Props.swift` | Record, sleeve, tonearm, lamp, speaker, frames |
| `Textures.swift`, `Drawing.swift` | Procedural wood/paper/grain, Core Graphics helpers |
| `Typography.swift` | The three lyric treatments and the track block |
| `MenuBar.swift`, `Settings.swift` | All configuration; there is no settings window |

All drawing happens in flipped contexts, so y grows downwards.
`drawImage` compensates for the flip that plain `CGContext.draw` would apply
to the image, and `perspectiveWarp` converts to Core Image's y-up
coordinates. Don't bypass either helper.

## Things that will bite you

**Don't repaint the scene per frame.** Painting a 5K room in software takes
well over a hundred milliseconds. The layer split is the whole performance
story: a turning record is one GPU transform, and a tick measures about
0.2ms. Backdrops cap at 2560 pixels wide because they're out of focus; the
furniture, sleeve, and record are separate cropped layers just under retina
scale, and identical displays share all of them. If you add a full-screen
layer, memory will climb by roughly 60MB per display.

**The record rotates before it's squashed.** `CATransform3DConcat(rotation,
scaleY)` in `SceneView.updateDynamic` is load-bearing. The other order makes
the disc wobble like a settling coin. The sheen is a separate unrotated
layer for the same reason: reflections don't turn with the vinyl.

**Anchor furniture to the deck, not to frame fractions.** This caused two
real bugs. The sleeve slid into the deck and then the record stack slid
under it, both on squarer displays where the furniture keeps its size and
the wall gets narrower. `roomLayout` places the deck first and guarantees
gaps on both sides, shrinking the stack when the room runs out.
`Tools/tests/main.swift` checks both gaps across five display shapes; keep
those checks passing.

**Track text has to measure itself.** Long DJ-mix and soundtrack names wrap
to two or three lines. `drawNowPlaying` measures the title and byline, shifts
the block up, reserves room for the controls, and only then places the
progress bar. Assuming one line puts the bar across the album name.

**Sleeve and label must share their lighting.** Both go through
`applyRoomLight`. When only the sleeve got the lamplight treatment, a blue
cover turned teal and tan on the jacket while the label kept the original
blue, and it looked like two different albums.

**Spotify's dictionary lies about duration.** It claims seconds and returns
milliseconds; `parseSnapshot` converts by magnitude. Spotify also exposes
repeat as a plain switch, so repeat-one isn't available there, while Apple
Music has off, all, and one.

**Windows sit at two specific levels.** The scene is one above
`.desktopWindow`, which puts it under the icons and it ignores the mouse
entirely. The controls can't live in that window, so they're a second small
window one above `.desktopIconWindow`: clickable, but still below every
ordinary window.

## Behaviour worth preserving

- Whoever is actually playing wins. If both players are paused, Vinyl stays
  with the record already on the platter instead of flapping between albums.
- Covered desktops rest. `checkCoverage` samples a grid against ordinary
  windows every few seconds, and a hidden display stops animating and slows
  its polling. Sleep, lock, and pause stop the clock outright.
- The platter eases up to 33⅓ and coasts down more slowly than it spun up.
  The stylus position comes from real arm geometry — fixed arm length
  intersecting the current groove — so it arcs properly and parks when the
  music stops.
- Lyrics that don't match the user's edit get rejected rather than shown
  drifting. A miss isn't cached to disk, because it might be a flaky network.
- Artwork falls back to Apple's public catalogue only when the player had
  nothing, and the match is scored: searching by song works far better than
  searching by album, and a doubtful cover loses to the house sleeve.

## Testing

- `Tools/tests/main.swift` — parsers, arm geometry, layout gaps, and the live
  lyric and artwork endpoints. It also compiles every AppleScript against the
  real dictionaries, which catches vocabulary mistakes without sending events.
- `Tools/render/main.swift OUTDIR ARPDIR [WxH] [filter]` — every scene as a
  PNG, including transparent, idle, paused, and long-names cases.
- `Tools/layers/main.swift OUTDIR` — the live layer tree. Keep this one: the
  software renderer can't show flipped layer contents or a transform applied
  in the wrong order.
- `Tools/controls/main.swift OUT.png` — clicks every transport button in demo
  mode, so you don't have to touch what the user is listening to.
- `Tools/perf/main.swift` — frame cost. Note that it must reuse one backing
  context; allocating a 5K bitmap per frame measures the allocator.

Avoid sending Apple Events from the interpreter during development. The
Automation prompt would be attributed to the interpreter rather than the app,
which wastes a grant and confuses the user.

## Current state and sensible next steps

The live path is confirmed with Apple Music: track, its own artwork, paused
state, and the previous cover landing in the stack. Spotify's scripts compile
and its parsing is covered, but it hasn't had the same live test. Memory sits
around 320MB on one display and roughly 480MB across two 5K displays plus
Sidecar, with near-zero CPU while paused or covered.

The scenes are illustrations, and procedural drawing has a ceiling that
photographic assets don't. The lamp and speaker still look painted if you
stare at them. Replacing the backdrops with rendered or generated images is
the obvious next step for realism, and `ScenePieces` already separates the
backdrop from the live sleeve, record, and type, so that swap shouldn't need
an architecture change. Smaller things that would help: seek by dragging the
progress bar, a volume control, and trimming memory further only if the user
accepts visibly lower painted resolution.

One limit isn't a bug: Vinyl follows the desktop app. If Spotify is playing
on a phone, the Mac app doesn't report a local track, so neither does Vinyl.
