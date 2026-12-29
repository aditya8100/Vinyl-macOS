import AppKit
import Foundation

extension Notification.Name {
    static let vinylSettingsChanged = Notification.Name("VinylSettingsChanged")
    static let vinylPlaybackChanged = Notification.Name("VinylPlaybackChanged")
}

/// All user-facing preferences, persisted in UserDefaults. Every change posts
/// `vinylSettingsChanged`, which the desktop windows and menu both listen to.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private init() {
        d.register(defaults: [
            "scene": SceneKind.listeningRoom.rawValue,
            "lyricsStyle": LyricsStyle.wall.rawValue,
            "source": SourcePreference.automatic.rawValue,
            "showBackground": true,
            "showNowPlaying": true,
            "showControls": true,
            "allDisplays": true,
            "selectedDisplays": [String](),
        ])
    }

    private func notify() { NotificationCenter.default.post(name: .vinylSettingsChanged, object: self) }

    var scene: SceneKind {
        get { SceneKind(rawValue: d.string(forKey: "scene") ?? "") ?? .listeningRoom }
        set { d.set(newValue.rawValue, forKey: "scene"); notify() }
    }
    var lyricsStyle: LyricsStyle {
        get { LyricsStyle(rawValue: d.string(forKey: "lyricsStyle") ?? "") ?? .wall }
        set { d.set(newValue.rawValue, forKey: "lyricsStyle"); notify() }
    }
    var sourcePreference: SourcePreference {
        get { SourcePreference(rawValue: d.string(forKey: "source") ?? "") ?? .automatic }
        set { d.set(newValue.rawValue, forKey: "source"); notify() }
    }
    /// When false the window is fully transparent, so the turntable sits
    /// directly on whatever wallpaper the user already has.
    var showBackground: Bool {
        get { d.bool(forKey: "showBackground") }
        set { d.set(newValue, forKey: "showBackground"); notify() }
    }
    var showNowPlaying: Bool {
        get { d.bool(forKey: "showNowPlaying") }
        set { d.set(newValue, forKey: "showNowPlaying"); notify() }
    }
    var showControls: Bool {
        get { d.bool(forKey: "showControls") }
        set { d.set(newValue, forKey: "showControls"); notify() }
    }
    var allDisplays: Bool {
        get { d.bool(forKey: "allDisplays") }
        set { d.set(newValue, forKey: "allDisplays"); notify() }
    }
    var selectedDisplays: Set<String> {
        get { Set(d.stringArray(forKey: "selectedDisplays") ?? []) }
        set { d.set(Array(newValue), forKey: "selectedDisplays"); notify() }
    }

    func wantsDisplay(_ uuid: String) -> Bool {
        allDisplays || selectedDisplays.contains(uuid)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    /// Stable across restarts and cable swaps, unlike the CGDirectDisplayID.
    var displayUUID: String {
        if let cf = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, cf) as String
        }
        return "display-\(displayID)"
    }
    var friendlyName: String {
        let name = localizedName
        let w = Int(frame.width), h = Int(frame.height)
        return name.isEmpty ? "Display (\(w)×\(h))" : "\(name) (\(w)×\(h))"
    }
}
