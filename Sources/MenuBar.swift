import AppKit
import ServiceManagement

/// Vinyl has no window to configure, so the menu bar holds everything. The
/// menu rebuilds each time it opens, which keeps displays, permissions, and
/// whatever's playing honest without any extra observation.
final class MenuBarController: NSObject, NSMenuDelegate {
    private var item: NSStatusItem!

    func install() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = discIcon()
            button.toolTip = "Vinyl"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    /// A little record, drawn rather than borrowed, so it stays a template
    /// image that follows the menu bar's own colour.
    private func discIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let c = CGPoint(x: rect.midX, y: rect.midY)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(CGPath(ellipseIn: ellipseRect(center: c, rx: 8.4, ry: 8.4), transform: nil))
            ctx.fillPath()
            ctx.setBlendMode(.clear)
            for r in [6.6, 5.2] as [CGFloat] {
                ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.55).cgColor)
                ctx.setLineWidth(0.9)
                ctx.addPath(CGPath(ellipseIn: ellipseRect(center: c, rx: r, ry: r), transform: nil))
                ctx.strokePath()
            }
            ctx.addPath(CGPath(ellipseIn: ellipseRect(center: c, rx: 3.1, ry: 3.1), transform: nil))
            ctx.fillPath()
            ctx.setBlendMode(.normal)
            ctx.addPath(CGPath(ellipseIn: ellipseRect(center: c, rx: 1.0, ry: 1.0), transform: nil))
            ctx.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = Settings.shared
        let p = PlayerController.shared

        if let track = p.playback.track {
            let header = NSMenuItem(title: "\(track.title)\n\(track.artist) — \(track.album)",
                                    action: nil, keyEquivalent: "")
            header.attributedTitle = headerText(track)
            header.isEnabled = false
            menu.addItem(header)
            menu.addItem(.separator())
            let transport = [
                (p.playback.isPlaying ? "Pause" : "Play", #selector(playPause),
                 p.playback.isPlaying ? "pause.fill" : "play.fill"),
                ("Next Track", #selector(nextTrack), "forward.fill"),
                ("Previous Track", #selector(previousTrack), "backward.fill"),
            ]
            for (title, action, symbol) in transport {
                let it = add(menu, title, action, key: title == "Play" || title == "Pause" ? " " : "")
                it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            }
            let shuffle = add(menu, "Shuffle", #selector(toggleShuffle))
            shuffle.state = p.playback.shuffle ? .on : .off
            shuffle.image = NSImage(systemSymbolName: "shuffle", accessibilityDescription: "Shuffle")
            let repeatItem = add(menu, "Repeat: \(p.playback.repeatMode.title)", #selector(cycleRepeat))
            repeatItem.state = p.playback.repeatMode == .off ? .off : .on
            repeatItem.image = NSImage(
                systemSymbolName: p.playback.repeatMode == .one ? "repeat.1" : "repeat",
                accessibilityDescription: "Repeat")
            repeatItem.toolTip = track.source == .spotify
                ? "Spotify only exposes repeat as a switch, so there's no repeat-one here."
                : "Cycles off, all, and one."
        } else {
            let header = NSMenuItem(title: "Nothing playing", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
        }
        let denied = p.denied.sorted(by: { $0.rawValue < $1.rawValue })
        let stuck = p.stuckSources
        if !stuck.isEmpty {
            // The reset clears our whole Automation decision and re-asks every
            // denied player, so one item covers all of them.
            let title = stuck.count == 1
                ? "Reset \(stuck.first!.title) Permission & Ask Again"
                : "Reset Permissions & Ask Again"
            let reset = NSMenuItem(title: title, action: #selector(resetPermissionAndRetry),
                                   keyEquivalent: "")
            reset.target = self
            reset.image = NSImage(systemSymbolName: "exclamationmark.triangle",
                                  accessibilityDescription: nil)
            menu.addItem(reset)
        } else {
            for source in denied {
                let it = NSMenuItem(title: "Connect to \(source.title)…",
                                    action: #selector(connectSource(_:)), keyEquivalent: "")
                it.target = self
                it.representedObject = source.rawValue
                it.image = NSImage(systemSymbolName: "exclamationmark.triangle",
                                   accessibilityDescription: nil)
                menu.addItem(it)
            }
        }
        if !denied.isEmpty {
            let settings = NSMenuItem(title: "Open Automation Settings",
                                      action: #selector(openAutomationSettings), keyEquivalent: "")
            settings.target = self
            menu.addItem(settings)
        }
        menu.addItem(.separator())

        section(menu, "Scene")
        for scene in SceneKind.allCases {
            let it = add(menu, scene.title, #selector(chooseScene(_:)))
            it.representedObject = scene.rawValue
            it.state = s.scene == scene ? .on : .off
            it.indentationLevel = 1
        }
        menu.addItem(.separator())

        let lyrics = NSMenu()
        for style in LyricsStyle.allCases {
            let it = add(lyrics, style.title, #selector(chooseLyrics(_:)))
            it.representedObject = style.rawValue
            it.state = s.lyricsStyle == style ? .on : .off
        }
        submenu(menu, "Synced Lyrics", lyrics, note: s.lyricsStyle.title)

        let displays = NSMenu()
        let all = add(displays, "Every Display", #selector(allDisplays))
        all.state = s.allDisplays ? .on : .off
        displays.addItem(.separator())
        for screen in NSScreen.screens {
            let it = add(displays, screen.friendlyName, #selector(toggleDisplay(_:)))
            it.representedObject = screen.displayUUID
            it.state = s.wantsDisplay(screen.displayUUID) ? .on : .off
            it.indentationLevel = 1
        }
        submenu(menu, "Displays", displays,
                note: s.allDisplays ? "All" : "\(s.selectedDisplays.count) of \(NSScreen.screens.count)")

        let sources = NSMenu()
        for pref in SourcePreference.allCases {
            let available = pref.sources.contains { $0.isInstalled }
            let it = add(sources, pref.title, #selector(chooseSource(_:)))
            it.representedObject = pref.rawValue
            it.state = s.sourcePreference == pref ? .on : .off
            it.isEnabled = available
        }
        submenu(menu, "Music From", sources, note: s.sourcePreference.title)
        menu.addItem(.separator())

        let background = add(menu, "Show the Room", #selector(toggleBackground))
        background.state = s.showBackground ? .on : .off
        background.toolTip = "Off puts the turntable straight on your own wallpaper."
        let nowPlaying = add(menu, "Show Track and Artist", #selector(toggleNowPlaying))
        nowPlaying.state = s.showNowPlaying ? .on : .off
        let controls = add(menu, "Show Music Controls", #selector(toggleControls))
        controls.state = s.showControls ? .on : .off
        let login = add(menu, "Launch at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())

        let demo = add(menu, "Preview with Sample Records", #selector(toggleDemo))
        demo.state = p.demo ? .on : .off
        add(menu, "Check for Updates…", #selector(checkForUpdates))
        add(menu, "About Vinyl", #selector(about))
        add(menu, "Quit Vinyl", #selector(quit), key: "q")
    }

    private func headerText(_ track: Track) -> NSAttributedString {
        let out = NSMutableAttributedString(
            string: track.title,
            attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                         .foregroundColor: NSColor.labelColor])
        out.append(NSAttributedString(
            string: "\n\(track.artist) — \(track.album)\n\(track.source.title)",
            attributes: [.font: NSFont.systemFont(ofSize: 11),
                         .foregroundColor: NSColor.secondaryLabelColor]))
        return out
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        menu.addItem(it)
        return it
    }
    private func section(_ menu: NSMenu, _ title: String) {
        if #available(macOS 14.0, *) {
            menu.addItem(.sectionHeader(title: title))
        } else {
            let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            it.isEnabled = false
            menu.addItem(it)
        }
    }
    private func submenu(_ menu: NSMenu, _ title: String, _ sub: NSMenu, note: String) {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.submenu = sub
        if #available(macOS 14.0, *) { it.badge = NSMenuItemBadge(string: note) }
        menu.addItem(it)
    }

    // MARK: - Actions

    @objc private func chooseScene(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let scene = SceneKind(rawValue: raw) else { return }
        Settings.shared.scene = scene
    }
    @objc private func chooseLyrics(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = LyricsStyle(rawValue: raw) else { return }
        Settings.shared.lyricsStyle = style
    }
    @objc private func chooseSource(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let pref = SourcePreference(rawValue: raw) else { return }
        Settings.shared.sourcePreference = pref
    }
    @objc private func toggleBackground() {
        Settings.shared.showBackground.toggle()
    }
    @objc private func toggleControls() { Settings.shared.showControls.toggle() }
    @objc private func toggleNowPlaying() {
        Settings.shared.showNowPlaying.toggle()
    }
    @objc private func allDisplays() { Settings.shared.allDisplays = true }
    @objc private func toggleDisplay(_ sender: NSMenuItem) {
        guard let uuid = sender.representedObject as? String else { return }
        let s = Settings.shared
        // Starting from "every display", unticking one means "the rest".
        var selected = s.allDisplays ? Set(NSScreen.screens.map(\.displayUUID)) : s.selectedDisplays
        if selected.contains(uuid) {
            guard selected.count > 1 else { return }   // Vinyl has to live somewhere
            selected.remove(uuid)
        } else { selected.insert(uuid) }
        s.allDisplays = false
        s.selectedDisplays = selected
    }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Vinyl couldn't change the login item"
            alert.informativeText = "macOS said: \(error.localizedDescription)\n\nThis usually means Vinyl isn't running from its app bundle yet. Move Vinyl.app to Applications and try again."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
    @objc private func toggleDemo() {
        PlayerController.shared.setDemo(!PlayerController.shared.demo)
    }
    @objc private func playPause() { PlayerController.shared.send("playpause") }
    @objc private func nextTrack() { PlayerController.shared.send("next track") }
    @objc private func previousTrack() { PlayerController.shared.send("previous track") }
    @objc private func toggleShuffle() { PlayerController.shared.toggleShuffle() }
    @objc private func cycleRepeat() { PlayerController.shared.cycleRepeat() }
    @objc private func connectSource(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let source = MusicSource(rawValue: raw) else { return }
        PlayerController.shared.connectSource(source)
    }
    @objc private func resetPermissionAndRetry() {
        PlayerController.shared.resetAccessAndRetry()
    }
    @objc private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func checkForUpdates() { UpdaterController.shared.checkForUpdates() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func about() {
        let alert = NSAlert()
        alert.messageText = "Vinyl"
        alert.informativeText = """
            A turntable on your desktop that plays whatever Spotify or Apple \
            Music is playing, sleeve and all. It reads both players locally, \
            so there's no account and nothing to sign into.

            The rooms are painted in code rather than photographed, the \
            tonearm tracks inward with the song, and the animation rests \
            whenever the desktop is covered. Synced lyrics come from LRCLIB.
            """
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
