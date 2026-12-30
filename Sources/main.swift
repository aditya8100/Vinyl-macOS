import AppKit
import Foundation

// Vinyl — a turntable on your desktop.
//
//   Vinyl                 live, from Spotify or Apple Music
//   Vinyl --demo          sample records, changing every fifty seconds
//   Vinyl --window        an ordinary resizable window instead of the desktop
//   Vinyl --scene afterHours --lyrics vellum
//   Vinyl --icon out.png  write the app icon and exit

let arguments = Array(CommandLine.arguments.dropFirst())

func value(for flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

if arguments.contains("--help") || arguments.contains("-h") {
    print("""
    Vinyl — a turntable on your desktop that plays whatever Spotify or Apple Music is playing.

      --demo            sample records instead of a live player
      --window          run in an ordinary window, for looking at the scenes
      --scene NAME      listeningRoom, afterHours, or turntable
      --lyrics NAME     off, wall, vellum, or subtitles
      --no-background   turntable only, on your own wallpaper
      --icon PATH       write the app icon and exit
    """)
    exit(0)
}

if let path = value(for: "--icon") {
    guard let icon = appIcon(size: 1024) else { exit(1) }
    exit(writePNG(icon, to: URL(fileURLWithPath: path)) ? 0 : 1)
}

if let raw = value(for: "--scene"), let scene = SceneKind(rawValue: raw) {
    Settings.shared.scene = scene
}
if let raw = value(for: "--lyrics"), let style = LyricsStyle(rawValue: raw) {
    Settings.shared.lyricsStyle = style
}
if arguments.contains("--no-background") { Settings.shared.showBackground = false }

final class AppDelegate: NSObject, NSApplicationDelegate {
    let desktop = DesktopController()
    let menuBar = MenuBarController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        PlayerController.shared.demo = arguments.contains("--demo")
        if arguments.contains("--window") {
            NSApp.setActivationPolicy(.regular)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.title = "Vinyl"
            window.contentView = SceneView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
            window.contentAspectRatio = NSSize(width: 16, height: 9)
            window.center()
            desktop.previewWindow = window
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            NSApp.setActivationPolicy(.accessory)
        }
        menuBar.install()
        UpdaterController.shared.start()
        desktop.start()
        PlayerController.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        arguments.contains("--window")
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
