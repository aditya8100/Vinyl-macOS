import AppKit
import Foundation

// Both players publish a scripting dictionary, so Vinyl reads the current
// track straight from the app that's playing it. There's no account, no
// token, and nothing to renew — the only permission involved is macOS
// Automation, which the user grants once per player.

struct SourceSnapshot {
    var track: Track
    var isPlaying: Bool
    var shuffle = false
    var repeatMode: RepeatMode = .off
    var position: TimeInterval
    var sampledAt: TimeInterval
}

final class AppleScriptRunner {
    private var compiled: [String: NSAppleScript] = [:]

    /// Returns the script's result, or the Apple Event error number. The one
    /// worth knowing is -1743: the user said no in the Automation prompt.
    func run(_ key: String, _ source: String) -> (NSAppleEventDescriptor?, Int?) {
        let script: NSAppleScript
        if let cached = compiled[key] { script = cached }
        else {
            guard let made = NSAppleScript(source: source) else { return (nil, -1) }
            var error: NSDictionary?
            made.compileAndReturnError(&error)
            if let error { return (nil, error[NSAppleScript.errorNumber] as? Int ?? -1) }
            compiled[key] = made
            script = made
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error { return (nil, error[NSAppleScript.errorNumber] as? Int ?? -1) }
        return (result, nil)
    }
}

let fieldSeparator = "\u{1F}"

func spotifyScript() -> String {
    """
    tell application id "com.spotify.client"
        if player state is stopped then return "stopped"
        set t to current track
        set sep to character id 31
        set stateText to "paused"
        if player state is playing then set stateText to "playing"
        set artURL to ""
        try
            set artURL to artwork url of t
        end try
        set albumArtist to ""
        try
            set albumArtist to album artist of t
        end try
        return stateText & sep & (player position as text) & sep & ¬
            (id of t) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & ¬
            albumArtist & sep & (duration of t as text) & sep & artURL & sep & (shuffling as text) & sep & (repeating as text)
    end tell
    """
}

func musicScript() -> String {
    """
    tell application id "com.apple.Music"
        if player state is stopped then return "stopped"
        set t to current track
        set sep to character id 31
        set stateText to "paused"
        if player state is playing or player state is fast forwarding then set stateText to "playing"
        set repeatText to "off"
        if song repeat is all then set repeatText to "all"
        if song repeat is one then set repeatText to "one"
        return stateText & sep & (player position as text) & sep & ¬
            (persistent ID of t) & sep & (name of t) & sep & (artist of t) & sep & ¬
            (album of t) & sep & (album artist of t) & sep & (duration of t as text) & sep & "" & sep & (shuffle enabled as text) & sep & repeatText
    end tell
    """
}

func parseSnapshot(_ text: String, source: MusicSource, sampledAt: TimeInterval) -> SourceSnapshot? {
    let f = text.components(separatedBy: fieldSeparator)
    guard f.count >= 9, !f[3].isEmpty else { return nil }
    var duration = Double(f[7]) ?? 0
    // Spotify's dictionary claims seconds and returns milliseconds. Nothing
    // a person plays runs past about five hours, so the size tells us which.
    if source == .spotify, duration > 18000 { duration /= 1000 }
    let track = Track(source: source, id: f[2].isEmpty ? "\(f[3])|\(f[4])" : f[2],
                      title: f[3], artist: f[4], album: f[5], albumArtist: f[6],
                      duration: duration,
                      artworkURL: f[8].hasPrefix("http") ? URL(string: f[8]) : nil)
    var snapshot = SourceSnapshot(track: track,
                                  isPlaying: f[0].contains("playing") || f[0] == "kPSP",
                                  position: Double(f[1]) ?? 0, sampledAt: sampledAt)
    if f.count > 9 { snapshot.shuffle = f[9] == "true" }
    if f.count > 10 {
        // Spotify only publishes a switch; Apple Music has all three states.
        snapshot.repeatMode = f[10] == "true" ? .all : (RepeatMode(rawValue: f[10]) ?? .off)
    }
    return snapshot
}

/// Watches both players and publishes one playback state, its artwork, and
/// its lyrics. Polling is the reliable part; the players' own notifications
/// just make track changes feel immediate.
final class PlayerController {
    static let shared = PlayerController()

    private(set) var playback = Playback()
    let artwork = ArtworkState()
    private(set) var lyrics: [LyricLine] = []
    private(set) var denied: Set<MusicSource> = []
    var demo = false
    /// Set by the app when every desktop is covered, so a hidden wallpaper
    /// isn't asking Spotify how it's doing every second.
    var resting = false { didSet { if resting != oldValue { schedule() } } }

    private let queue = DispatchQueue(label: "vinyl.player", qos: .userInitiated)
    private let scripts = AppleScriptRunner()
    private let artProvider = ArtworkProvider()
    private let lyricsProvider = LyricsProvider()
    private var timer: Timer?
    private var polling = false
    private var lyricsKey = ""
    private lazy var defaultArt: CGImage? = defaultAlbumArt()
    private var demoStart = ProcessInfo.processInfo.systemUptime
    private var demoPaused = false

    var currentArt: CGImage { artwork.current ?? defaultArt ?? artwork.previous! }

    var idleNote: String? {
        if let source = denied.first {
            return "Vinyl needs permission to read \(source.title). You can allow it in Privacy & Security → Automation."
        }
        let running = MusicSource.allCases.filter(\.isRunning)
        if running.isEmpty { return "Put a record on in Spotify or Apple Music." }
        return nil
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                // The player needs a beat to settle its own state first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { self?.poll() }
            }
        }
        NotificationCenter.default.addObserver(
            forName: .vinylSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.poll()
        }
        schedule()
        poll()
    }

    private func schedule() {
        timer?.invalidate()
        // Notifications announce every change that matters, so polling only
        // has to catch seeks and keep the clock honest. Paused, it can loaf.
        let interval: TimeInterval = resting ? 10 : (playback.isPlaying ? 2.0 : 5.0)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer?.tolerance = interval * 0.25
    }

    func poll() {
        guard !polling else { return }
        polling = true
        if demo {
            polling = false
            applyDemo()
            return
        }
        let preference = Settings.shared.sourcePreference
        queue.async { [weak self] in
            guard let self else { return }
            var snapshots: [SourceSnapshot] = []
            var deniedNow: Set<MusicSource> = []
            for source in preference.sources where source.isRunning {
                let before = ProcessInfo.processInfo.systemUptime
                let (result, error) = self.scripts.run(
                    source.rawValue, source == .spotify ? spotifyScript() : musicScript())
                let sampled = (before + ProcessInfo.processInfo.systemUptime) / 2
                if error == -1743 { deniedNow.insert(source); continue }
                guard let text = result?.stringValue, text != "stopped",
                      let snapshot = parseSnapshot(text, source: source, sampledAt: sampled)
                else { continue }
                snapshots.append(snapshot)
            }
            DispatchQueue.main.async {
                self.polling = false
                self.denied = deniedNow
                self.apply(snapshots)
            }
        }
    }

    /// Whoever is actually playing wins. If both are paused we stay with the
    /// record already on the platter, so the wallpaper doesn't flap between
    /// two albums because someone left Spotify open yesterday.
    private func apply(_ snapshots: [SourceSnapshot]) {
        let currentSource = playback.track?.source
        let playing = snapshots.filter(\.isPlaying)
        let chosen = playing.first { $0.track.source == currentSource } ?? playing.first
            ?? snapshots.first { $0.track.source == currentSource } ?? snapshots.first
        guard let chosen else {
            if playback.track != nil {
                playback = Playback()
                lyrics = []; lyricsKey = ""
                artwork.setCurrent(nil)
                publish()
            }
            return
        }
        let changed = chosen.track.key != playback.track?.key
        // A seek while paused moves the tonearm and the lyric, so it counts
        // as news even though nothing else about the state moved.
        let seeked = !changed && abs(chosen.position - playback.position(at: chosen.sampledAt)) > 2
        let stateChanged = changed || seeked || chosen.isPlaying != playback.isPlaying
            || chosen.shuffle != playback.shuffle || chosen.repeatMode != playback.repeatMode
        playback = Playback(track: chosen.track, isPlaying: chosen.isPlaying,
                            shuffle: chosen.shuffle, repeatMode: chosen.repeatMode,
                            position: chosen.position, sampledAt: chosen.sampledAt)
        if changed {
            loadArtwork(for: chosen.track)
            loadLyrics(for: chosen.track)
        }
        if stateChanged { publish() }
    }

    private func publish() {
        schedule()
        NotificationCenter.default.post(name: .vinylPlaybackChanged, object: self)
    }

    private func loadArtwork(for track: Track) {
        queue.async { [weak self] in
            guard let self else { return }
            self.artProvider.artwork(for: track, musicBytes: { [weak self] in
                guard let self, !self.demo else { return nil }
                let (result, _) = self.scripts.run("music-art", """
                    tell application id "com.apple.Music"
                        if (count of artworks of current track) is 0 then return ""
                        return raw data of artwork 1 of current track
                    end tell
                    """)
                guard let result, result.stringValue != "" else { return nil }
                return result.data
            }) { [weak self] image in
                guard let self, self.playback.track?.key == track.key else { return }
                self.artwork.setCurrent(image ?? self.defaultArt)
                self.publish()
            }
        }
    }

    private func loadLyrics(for track: Track) {
        lyrics = []
        lyricsKey = track.key
        guard Settings.shared.lyricsStyle != .off else { return }
        lyricsProvider.lyrics(for: track) { [weak self] lines in
            guard let self, self.lyricsKey == track.key else { return }
            self.lyrics = lines
            self.publish()
        }
    }

    /// Lyrics may have been off when the track started.
    func lyricsStyleChanged() {
        if let track = playback.track, lyrics.isEmpty { loadLyrics(for: track) }
    }

    /// `--demo`: a short set that changes record every fifty seconds, so the
    /// scenes, the crossfades, and the lyrics can all be judged on a Mac that
    /// isn't playing anything. Art and lyrics take the normal paths.
    private func applyDemo() {
        let set: [(String, String, String, TimeInterval, TimeInterval)] = [
            ("Time", "Pink Floyd", "The Dark Side of the Moon", 421, 150),
            ("Flashing Lights", "Kanye West", "Graduation", 238, 40),
            ("Dreams", "Fleetwood Mac", "Rumours", 254, 30),
            ("So What", "Miles Davis", "Kind of Blue", 562, 60),
        ]
        let elapsed = ProcessInfo.processInfo.systemUptime - demoStart
        let slot = 50.0
        let index = Int(elapsed / slot) % set.count
        let item = set[index]
        let track = Track(source: index % 2 == 0 ? .spotify : .music, id: "demo\(index)",
                          title: item.0, artist: item.1, album: item.2, albumArtist: item.1,
                          duration: item.3, artworkURL: nil)
        let position = item.4 + elapsed.truncatingRemainder(dividingBy: slot)
        let changed = track.key != playback.track?.key
        let shuffle = playback.shuffle, repeatMode = playback.repeatMode
        playback = Playback(track: track, isPlaying: !demoPaused, position: position)
        playback.shuffle = shuffle; playback.repeatMode = repeatMode
        if changed {
            loadArtwork(for: track)
            loadLyrics(for: track)
            publish()
        }
    }

    func setDemo(_ on: Bool) {
        demo = on
        demoStart = ProcessInfo.processInfo.systemUptime
        playback = Playback()
        lyrics = []; lyricsKey = ""
        artwork.setCurrent(nil)
        publish()
        poll()
    }

    /// Transport, for the menu. Only ever sent to the player already playing.
    func send(_ command: String) {
        if demo {
            switch command {
            case "playpause": demoPaused.toggle()
            case "next track": demoStart -= 50
            case "previous track": demoStart += 50
            default: break
            }
            poll(); publish(); return
        }
        runCommand(command) { _ in command }
    }

    func toggleShuffle() {
        if demo { playback.shuffle.toggle(); publish(); return }
        runCommand("shuffle") { source in
            source == .spotify ? "set shuffling to not shuffling"
                               : "set shuffle enabled to not shuffle enabled"
        }
    }

    /// Apple Music cycles off → all → one. Spotify's dictionary only
    /// publishes a switch, so repeat-one isn't something it will hand over.
    func cycleRepeat() {
        if demo {
            playback.repeatMode = playback.repeatMode == .off ? .all
                                : playback.repeatMode == .all ? .one : .off
            publish(); return
        }
        let next: RepeatMode = playback.track?.source == .spotify
            ? (playback.repeatMode == .off ? .all : .off)
            : (playback.repeatMode == .off ? .all : playback.repeatMode == .all ? .one : .off)
        runCommand("repeat-\(next.rawValue)") { source in
            source == .spotify ? "set repeating to \(next != .off)"
                               : "set song repeat to \(next.rawValue)"
        }
    }

    private func runCommand(_ key: String, _ body: @escaping (MusicSource) -> String) {
        guard let source = playback.track?.source, source.isRunning, !demo else { return }
        queue.async { [weak self] in
            _ = self?.scripts.run("cmd-\(source.rawValue)-\(key)",
                                  "tell application id \"\(source.bundleID)\" to \(body(source))")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.poll() }
        }
    }
}
