<p align="center">
  <img src="Resources/icon.png" width="160" alt="Vinyl app icon: a record on a wooden desk with the tonearm down">
</p>

# Vinyl for macOS

**Your streams, on wax.** Vinyl puts a turntable on your desktop that plays
whatever Spotify or Apple Music is playing right now. The sleeve stands on
the desk, the record spins at a true 33⅓, the tonearm tracks inward as the
song plays — and when the track changes, the last record lands in the stack
beside it.

macOS only, with no account and nothing to sign into. Vinyl reads both
players through the scripting dictionaries they already publish, so the only
permission involved is the macOS Automation prompt, once per player.

![The Listening Room: a turntable on a wooden desk, the album sleeve beside it, lyrics on the wall, and the now-playing track](Resources/screenshot-listening-room.png)

## Install it

You don't need the source code or developer tools — just grab the app:

1. Download the latest `Vinyl-*-macOS.zip` from the
   [Releases page](https://github.com/aditya8100/Vinyl-macOS/releases/latest).
2. Unzip it and drag `Vinyl.app` to Applications.
3. Open it — macOS asks you to confirm once, and never again.
4. Approve the Automation prompt for Spotify or Apple Music when it appears.

Requires macOS 14 or later. The download is built for Apple Silicon; on an
Intel Mac, build from source instead (one command — see below). To keep Vinyl
around, turn on Launch at Login from the menu.

## The three scenes

- **Listening Room** — morning light through blinds, a woodblock print, and a
  bookshelf speaker.
- **After Hours** — the same desk by lamplight, with a dark still life and the
  record you just took off lying in front of the lamp.
- **Turntable** — looking down at the deck, coffee included.

Everything is painted in code rather than photographed. The wood grain, the
blind shadows, the pictures inside the frames, and the glass dome are all
procedural, which is why the app is five megabytes and doesn't care what
resolution your display is.

## What's on the record

- **Your album art, live.** Spotify hands over a cover URL and Apple Music
  gives the bytes directly. When a streamed track arrives without art, Vinyl
  falls back to Apple's public catalogue, and it will refuse a doubtful match
  rather than put the wrong sleeve on your desk.
- **Now playing.** Track, artist, album, and where you are in the song. The
  platter coasts down when you pause, and the arm parks itself when the music
  stops.
- **Synced lyrics**, in every scene: painted on the wall, printed on a vellum
  inner sleeve, or shown as subtitles. Lyrics come from
  [LRCLIB](https://lrclib.net), which is free and doesn't ask for a key. A song
  nobody has transcribed simply doesn't show any words.
- **Your wallpaper, your way.** Turn the room off and the window goes fully
  transparent, so the turntable sits straight on whatever you already had.
- **Every display, or one.** Pick which screens get Vinyl; the rest keep their
  own wallpaper, because nothing is covering it.
- **It lives in the menu bar.** Scenes, lyrics, displays, source, transport,
  and launch at login are all in there.
- **Easy on the battery.** Each piece of a scene is painted once and handed to
  the GPU, so a turning record costs one transform. Vinyl also checks whether
  ordinary windows are hiding each desktop, and it rests the animation and
  slows its polling on the screens nobody can see. Sleep, lock, and pause all
  stop the clock entirely.

## Building it

You need the Command Line Tools and a network connection the first time (to
fetch Sparkle). There's no Xcode project.

```sh
./build.sh          # builds Vinyl.app here
./build.sh --run    # builds it, then launches it
```

You need macOS 14 or later. If `swiftc` is missing, `xcode-select --install`
gets you the Command Line Tools. The one dependency is Sparkle for in-app
updates, which `build.sh` fetches pinned-and-hashed on the first run;
everything else is AppKit, Core Image, and the standard library.

Signing is optional, with one annoyance if you skip it. An ad-hoc signature
identifies the build rather than the app, so macOS asks again for Automation
access to Spotify and Apple Music after every rebuild. A self-signed
certificate fixes that for good:

1. Open Keychain Access, then Certificate Assistant → Create a Certificate.
2. Name it `Vinyl Local`, choose Self Signed Root, and set the certificate
   type to Code Signing.
3. Run `./build.sh` again. It finds that identity by name.

Because you built it locally there's nothing for Gatekeeper to quarantine; if
macOS does complain, right-click the app and choose Open once.

## Trying it without playing anything

```sh
Vinyl.app/Contents/MacOS/Vinyl --demo            # sample records, changing every 50s
Vinyl.app/Contents/MacOS/Vinyl --demo --window   # in an ordinary window
Vinyl.app/Contents/MacOS/Vinyl --help
```

The menu has the same preview, so you can judge the scenes before you commit
to one.

## Working on it

`Tools/run.sh` runs the sources through the Swift interpreter, which is how
the scenes got iterated on before there was a signed bundle to launch:

```sh
Tools/run.sh Tools/tests/main.swift                       # parsers, geometry, live endpoints
Tools/run.sh Tools/render/main.swift /tmp/out /tmp/art    # every scene as a PNG
Tools/run.sh Tools/layers/main.swift /tmp/out             # the live layer tree
```

The layer test is the one worth keeping. The software renderer can't show you
flipped layer contents or a record transform applied in the wrong order, and
both of those look fine in a PNG while being wrong on the desktop.

## A few honest limits

- Vinyl follows the desktop app, not your phone. If Spotify is playing
  somewhere else, the Mac app doesn't report a local track and neither does
  Vinyl.
- Lyrics depend on LRCLIB having a transcription that matches your edit of the
  song. Vinyl rejects anything more than eight seconds off, because lyrics
  that drift look worse than none.
- The rooms are illustrations, not photographs. If you wanted the photographic
  look of the original, that means real rendered or generated assets, and the
  scene code would composite them in much the same way.

## License

Copyright © 2026 Aditya Deepak. All rights reserved — see [LICENSE](LICENSE).
Vinyl is free to download and use; the source is not licensed for reuse.
