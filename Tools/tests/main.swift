import AppKit
import Foundation

// Checks for the parts that don't need a screen: parsing what the players
// say, parsing lyrics, and the tonearm geometry. The network cases at the
// end talk to the real LRCLIB and catalogue endpoints.
var failures = 0
func check(_ name: String, _ condition: Bool, _ detail: String = "") {
    if condition { print("  ok   \(name)") }
    else { failures += 1; print("  FAIL \(name)  \(detail)") }
}
func near(_ a: Double, _ b: Double, _ t: Double = 0.01) -> Bool { abs(a - b) <= t }

print("player snapshots")
let sep = fieldSeparator
let spotify = ["playing", "42.5", "spotify:track:abc", "Time", "Pink Floyd",
               "The Dark Side of the Moon", "Pink Floyd", "421000",
               "https://i.scdn.co/image/x", "true", "true"].joined(separator: sep)
let s = parseSnapshot(spotify, source: .spotify, sampledAt: 100)
check("spotify parses", s != nil)
check("spotify duration is milliseconds in disguise", near(s?.track.duration ?? 0, 421), "\(s?.track.duration ?? -1)")
check("spotify position and state", s?.isPlaying == true && near(s?.position ?? 0, 42.5))
check("spotify artwork url kept", s?.track.artworkURL != nil)

let short = ["paused", "3", "spotify:track:d", "Interlude", "Someone", "Album", "", "45000", ""]
    .joined(separator: sep)
check("short spotify track still converts",
      near(parseSnapshot(short, source: .spotify, sampledAt: 0)?.track.duration ?? 0, 45))

let music = ["playing", "61.25", "ABC123", "Dreams", "Fleetwood Mac",
             "Rumours", "Fleetwood Mac", "254.0", "", "false", "one"].joined(separator: sep)
let m = parseSnapshot(music, source: .music, sampledAt: 0)
check("music duration stays in seconds", near(m?.track.duration ?? 0, 254))
check("music has no artwork url", m?.track.artworkURL == nil)
check("spotify shuffle and repeat switch", s?.shuffle == true && s?.repeatMode == .all)
check("music repeat one", m?.shuffle == false && m?.repeatMode == .one)
check("stopped and junk are rejected",
      parseSnapshot("stopped", source: .music, sampledAt: 0) == nil &&
      parseSnapshot("", source: .spotify, sampledAt: 0) == nil)
let separatorsInTitle = ["playing", "1", "id", "Song | With Pipes — and dashes", "A", "B", "", "100", ""]
    .joined(separator: sep)
check("punctuation in titles survives",
      parseSnapshot(separatorsInTitle, source: .music, sampledAt: 0)?.track.title
        == "Song | With Pipes — and dashes")

print("permission notes")
for source in MusicSource.allCases {
    check("\(source.rawValue) unasked points at the menu",
          permissionNote(for: source, asked: false, stuck: false).contains("Connect to \(source.title)"))
    let askedNote = permissionNote(for: source, asked: true, stuck: false)
    check("\(source.rawValue) asked points at Automation settings",
          askedNote.contains("Automation") && !askedNote.contains("Connect to"))
    check("\(source.rawValue) stuck offers reset",
          permissionNote(for: source, asked: true, stuck: true).contains("Reset & Ask Again"))
}
check("stuck wins over the other states",
      permissionNote(for: .spotify, asked: false, stuck: true).contains("Reset & Ask Again"))

print("updater menu")
let probeMenu = NSMenu()
MenuBarController().menuNeedsUpdate(probeMenu)
check("menu offers update checks",
      probeMenu.items.contains { $0.title == "Check for Updates…" })

// The scripts themselves have to compile against the real dictionaries.
for (name, source) in [("spotify", spotifyScript()), ("music", musicScript())] {
    let script = NSAppleScript(source: source)
    var error: NSDictionary?
    let ok = script?.compileAndReturnError(&error) ?? false
    check("\(name) script compiles", ok, "\(String(describing: error))")
}

for (name, source) in [
    ("spotify shuffle", "tell application id \"com.spotify.client\" to set shuffling to not shuffling"),
    ("spotify repeat", "tell application id \"com.spotify.client\" to set repeating to true"),
    ("music shuffle", "tell application id \"com.apple.Music\" to set shuffle enabled to not shuffle enabled"),
    ("music repeat", "tell application id \"com.apple.Music\" to set song repeat to one"),
    ("music transport", "tell application id \"com.apple.Music\" to playpause"),
    ("spotify transport", "tell application id \"com.spotify.client\" to next track"),
] {
    var error: NSDictionary?
    check("\(name) compiles", NSAppleScript(source: source)?.compileAndReturnError(&error) ?? false,
          "\(String(describing: error))")
}
print("playback clock")
var pb = Playback(track: s!.track, isPlaying: true, position: 42.5, sampledAt: 100)
check("position extrapolates between polls", near(pb.position(at: 103), 45.5))
pb.isPlaying = false
check("paused position holds still", near(pb.position(at: 500), 42.5))
pb.isPlaying = true
check("position never runs past the end", near(pb.position(at: 100000), 421))

print("lyrics parsing")
let lrc = """
[ti:Time]
[ar:Pink Floyd]
[offset:+500]
[02:27.67] Ticking away the moments
[02:34.9]You fritter and waste the hours
[02:42.460]
[03:00.00][04:00.00] A line that comes back
[03:00.00] duplicate stamp
not a lyric line
[61:02.5] far future
"""
let lines = parseLRC(lrc)
check("offset applies", near(lines.first?.time ?? 0, 148.17), "\(lines.first?.time ?? -1)")
check("one-digit fractions", near(lines[1].time, 155.4), "\(lines[1].time)")
check("blank break kept", lines[2].text.isEmpty)
check("repeated stamps expand", lines.filter { $0.text.contains("comes back") }.count == 2)
check("duplicate stamps collapse", !lines.contains { $0.text == "duplicate stamp" })
check("sorted", lines.map(\.time) == lines.map(\.time).sorted())
check("instrumental text yields nothing", parseLRC("[00:01.00] \n[00:05.00]").isEmpty)
check("title cleaning", cleanTitle("Time - Remastered 2011") == "Time"
      && cleanTitle("Flashing Lights (feat. Dwele)") == "Flashing Lights"
      && cleanTitle("So What") == "So What")
check("primary artist", primaryArtist("Kanye West, Dwele") == "Kanye West")

print("tonearm geometry")
// The stylus has to sit in the groove at both ends of a record, in every
// scene and on every shape of display.
for size in [CGSize(width: 1920, height: 1080), CGSize(width: 2560, height: 1440),
             CGSize(width: 3440, height: 1440), CGSize(width: 1164, height: 802),
             CGSize(width: 1080, height: 1920), CGSize(width: 1512, height: 982)] {
    let platters = [roomLayout(size, .listeningRoom).platter,
                    roomLayout(size, .afterHours).platter, topLayout(size).platter]
    for p in platters {
        let pivotPlan = CGPoint(x: p.pivot.x, y: p.center.y + (p.pivot.y - p.center.y) / p.squash)
        let d = hypot(pivotPlan.x - p.center.x, pivotPlan.y - p.center.y)
        for progress in [0.0, 0.5, 1.0] {
            let r = p.radius * lerp(0.925, 0.455, CGFloat(progress))
            check("arm reaches \(Int(size.width))x\(Int(size.height)) r=\(Int(r))",
                  d < p.armLength + r && d > abs(p.armLength - r),
                  "d=\(Int(d)) L=\(Int(p.armLength))")
        }
        check("record fits its display \(Int(size.width))x\(Int(size.height))",
              p.center.x - p.radius > -size.width * 0.05 &&
              p.center.x + p.radius < size.width * 1.05 &&
              p.center.y + p.radius * p.squash < size.height)
    }
}

for size in [CGSize(width: 2560, height: 1440), CGSize(width: 1164, height: 802),
             CGSize(width: 1512, height: 982), CGSize(width: 1080, height: 1920)] {
    for scene in [SceneKind.listeningRoom, .afterHours] {
        let L = roomLayout(size, scene)
        check("stack clears the deck \(Int(size.width))x\(Int(size.height))",
              L.stackCenter.x - L.stackWidth / 2 - L.plinthTop.br.x > 20 * L.u,
              "gap \(Int(L.stackCenter.x - L.stackWidth / 2 - L.plinthTop.br.x))")
        check("sleeve clears the deck \(Int(size.width))x\(Int(size.height))",
              L.plinthTop.bl.x - L.sleeve.br.x > 24 * L.u,
              "gap \(Int(L.plinthTop.bl.x - L.sleeve.br.x))")
    }
}
print("settings")
check("display uuids are stable and distinct",
      Set(NSScreen.screens.map(\.displayUUID)).count == NSScreen.screens.count,
      NSScreen.screens.map { "\($0.friendlyName)=\($0.displayUUID.prefix(8))" }.joined(separator: " "))

print("live lyrics and artwork")
let semaphore = DispatchSemaphore(value: 0)
let track = Track(source: .spotify, id: "x", title: "Time", artist: "Pink Floyd",
                  album: "The Dark Side of the Moon", albumArtist: "Pink Floyd",
                  duration: 421, artworkURL: nil)
LyricsProvider().lyrics(for: track) { lines in
    check("LRCLIB returns synced lines", lines.count > 15, "\(lines.count) lines")
    check("first line lands where the singing does",
          (lines.first?.time ?? 0) > 100 && (lines.first?.time ?? 0) < 200,
          "\(lines.first?.time ?? -1) \(lines.first?.text ?? "")")
    semaphore.signal()
}
_ = semaphore.wait(timeout: .now() + 20)

let artSemaphore = DispatchSemaphore(value: 0)
ArtworkProvider().artwork(for: track, musicBytes: { nil }) { image in
    check("catalogue fallback finds a cover", (image?.width ?? 0) >= 600,
          "\(image?.width ?? 0)x\(image?.height ?? 0)")
    artSemaphore.signal()
}
_ = artSemaphore.wait(timeout: .now() + 20)

let missSemaphore = DispatchSemaphore(value: 0)
let nonsense = Track(source: .music, id: "y", title: "Qqqqq Zzzzz Nonsense", artist: "Nobody At All",
                     album: "Nope", albumArtist: "", duration: 123, artworkURL: nil)
LyricsProvider().lyrics(for: nonsense) { lines in
    check("unknown song shows no words rather than an error", lines.isEmpty, "\(lines.count)")
    missSemaphore.signal()
}
_ = missSemaphore.wait(timeout: .now() + 20)

print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
exit(failures == 0 ? 0 : 1)
