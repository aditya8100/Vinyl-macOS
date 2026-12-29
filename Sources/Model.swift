import AppKit
import Foundation

enum SceneKind: String, CaseIterable {
    case listeningRoom, afterHours, turntable
    var title: String {
        switch self {
        case .listeningRoom: return "Listening Room"
        case .afterHours:    return "After Hours"
        case .turntable:     return "Turntable"
        }
    }
    var isRoom: Bool { self != .turntable }
}

enum LyricsStyle: String, CaseIterable {
    case off, wall, vellum, subtitles
    var title: String {
        switch self {
        case .off:       return "Off"
        case .wall:      return "Painted on the Wall"
        case .vellum:    return "Vellum Sleeve"
        case .subtitles: return "Subtitles"
        }
    }
}

enum MusicSource: String, CaseIterable {
    case spotify, music
    var title: String { self == .spotify ? "Spotify" : "Apple Music" }
    var bundleID: String { self == .spotify ? "com.spotify.client" : "com.apple.Music" }
    var appName: String { self == .spotify ? "Spotify" : "Music" }
    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
    var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}

enum SourcePreference: String, CaseIterable {
    case automatic, spotify, music
    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .spotify:   return "Spotify"
        case .music:     return "Apple Music"
        }
    }
    var sources: [MusicSource] {
        switch self {
        case .automatic: return [.spotify, .music]
        case .spotify:   return [.spotify]
        case .music:     return [.music]
        }
    }
}

struct Track: Equatable {
    var source: MusicSource
    var id: String               // stable per-source identity (Spotify URI / Music persistent ID)
    var title: String
    var artist: String
    var album: String
    var albumArtist: String
    var duration: TimeInterval
    var artworkURL: URL?         // Spotify hands us one directly; Music gives us the bytes
    var key: String { "\(source.rawValue)|\(id)" }
}

enum RepeatMode: String {
    case off, all, one
    var title: String {
        switch self { case .off: return "Off"; case .all: return "All"; case .one: return "One" }
    }
}

struct Playback {
    var track: Track? = nil
    var isPlaying = false
    var shuffle = false
    var repeatMode: RepeatMode = .off
    var position: TimeInterval = 0
    /// Monotonic clock reading taken when `position` was sampled, so we can
    /// extrapolate between polls instead of asking the player every frame.
    var sampledAt: TimeInterval = ProcessInfo.processInfo.systemUptime

    func position(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        guard let track else { return 0 }
        let p = isPlaying ? position + (now - sampledAt) : position
        return min(max(p, 0), track.duration > 0 ? track.duration : max(p, 0))
    }
    var progress: Double {
        guard let t = track, t.duration > 0 else { return 0 }
        return min(max(position() / t.duration, 0), 1)
    }
}

struct LyricLine {
    var time: TimeInterval
    var text: String
}

/// Album art currently on the platter, plus the previous sleeve (which lies
/// in the stack on the desk) and when the change happened, for crossfades.
final class ArtworkState {
    private(set) var current: CGImage?
    private(set) var previous: CGImage?
    private(set) var generation = 0
    private(set) var changedAt: TimeInterval = -100

    func setCurrent(_ image: CGImage?) {
        if let current { previous = current }
        current = image
        generation += 1
        changedAt = ProcessInfo.processInfo.systemUptime
    }
    /// 0 right after a track change, 1 once the new sleeve is fully in place.
    var transition: Double {
        min(max((ProcessInfo.processInfo.systemUptime - changedAt) / 0.8, 0), 1)
    }
}
