import AppKit
import Foundation

/// A window that sits on the desktop itself: above the wallpaper, below the
/// icons, on every Space, and never in the way of a click.
final class DesktopWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true
        hasShadow = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        animationBehavior = .none
        setFrame(screen.frame, display: true)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns the desktop windows and the one animation clock they share, so the
/// record turns at the same angle on every display.
final class DesktopController {
    private var windows: [String: DesktopWindow] = [:]
    private var controlWindows: [String: ControlsWindow] = [:]
    private var covered: Set<String> = []
    private var asleep = false
    private var timer: Timer?
    private var coverageTimer: Timer?
    private var angle: CGFloat = 0
    private var velocity: CGFloat = 0       // radians a second
    private var lastTick = ProcessInfo.processInfo.systemUptime
    var previewWindow: NSWindow?

    private let spinRate: CGFloat = 33.333 / 60 * 2 * .pi   // a real 33⅓

    func start() {
        NotificationCenter.default.addObserver(
            forName: .vinylSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            PlayerController.shared.lyricsStyleChanged()
            self?.rebuild()
            self?.redrawAll()
            self?.updateAnimation()
        }
        NotificationCenter.default.addObserver(
            forName: .vinylPlaybackChanged, object: nil, queue: .main) { [weak self] _ in
            self?.redrawAll()
            self?.updateAnimation()
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.rebuild(); self?.redrawAll()
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.asleep = true; self?.updateAnimation()
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.asleep = false
                PlayerController.shared.poll()
                self?.checkCoverage(); self?.redrawAll(); self?.updateAnimation()
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.asleep = true; self?.updateAnimation()
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.asleep = false; PlayerController.shared.poll(); self?.updateAnimation()
        }
        rebuild()
        checkCoverage()
        coverageTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            self?.checkCoverage()
        }
        coverageTimer?.tolerance = 0.6
        updateAnimation()
    }

    /// One window per chosen display, rebuilt from scratch whenever the
    /// display arrangement or the selection changes. Displays Vinyl isn't on
    /// simply keep their own wallpaper, because nothing is covering it.
    func rebuild() {
        guard previewWindow == nil else { return }
        let settings = Settings.shared
        var wanted: [String: NSScreen] = [:]
        for screen in NSScreen.screens where settings.wantsDisplay(screen.displayUUID) {
            wanted[screen.displayUUID] = screen
        }
        for (uuid, window) in windows where wanted[uuid] == nil {
            window.orderOut(nil)
            windows.removeValue(forKey: uuid)
        }
        for (uuid, window) in controlWindows where wanted[uuid] == nil || !settings.showControls {
            window.orderOut(nil)
            controlWindows.removeValue(forKey: uuid)
        }
        for (uuid, screen) in wanted {
            if let window = windows[uuid] {
                if window.frame != screen.frame {
                    window.setFrame(screen.frame, display: true)
                    (window.contentView as? SceneView)?.renderer.invalidate()
                }
                window.isOpaque = settings.showBackground
            } else {
                let window = DesktopWindow(screen: screen)
                window.contentView = SceneView(frame: NSRect(origin: .zero, size: screen.frame.size))
                window.isOpaque = settings.showBackground
                window.orderFrontRegardless()
                windows[uuid] = window
            }
            if settings.showControls {
                if let controls = controlWindows[uuid] {
                    controls.place(on: screen)
                } else {
                    let controls = ControlsWindow(screen: screen)
                    controls.orderFrontRegardless()
                    controlWindows[uuid] = controls
                }
            }
        }
    }

    func redrawAll() {
        for window in windows.values { (window.contentView as? SceneView)?.refresh() }
        for window in controlWindows.values { (window.contentView as? ControlsView)?.refresh() }
        (previewWindow?.contentView as? SceneView)?.refresh()
    }

    // MARK: - Animation and battery

    private var needsAnimation: Bool {
        let p = PlayerController.shared
        return p.playback.isPlaying || velocity > 0.01 || p.artwork.transition < 1
    }
    private var anythingVisible: Bool {
        if asleep { return false }
        if previewWindow != nil { return true }
        return windows.keys.contains { !covered.contains($0) }
    }

    func updateAnimation() {
        let shouldRun = needsAnimation && anythingVisible
        PlayerController.shared.resting = !anythingVisible
        if shouldRun, timer == nil {
            lastTick = ProcessInfo.processInfo.systemUptime
            // Thirty frames is plenty for a turning record, and half the
            // wakeups of sixty on a machine that's supposed to be idle.
            let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
            t.tolerance = 1.0 / 240.0
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !shouldRun {
            timer?.invalidate(); timer = nil
            // One last frame, so a paused record settles where it stopped
            // rather than wherever the timer happened to catch it.
            redrawAll()
        }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = CGFloat(min(now - lastTick, 0.25))
        lastTick = now
        // Belt drive: the platter takes a moment to reach speed and longer
        // to coast down, which is most of why pausing feels physical.
        let target: CGFloat = PlayerController.shared.playback.isPlaying ? spinRate : 0
        let tau: CGFloat = target > velocity ? 0.75 : 1.25
        velocity += (target - velocity) * (1 - exp(-dt / tau))
        if target == 0, velocity < 0.008 { velocity = 0 }
        angle = (angle + velocity * dt).truncatingRemainder(dividingBy: 2 * .pi)
        for (uuid, window) in windows where !covered.contains(uuid) {
            (window.contentView as? SceneView)?.frame(angle)
        }
        (previewWindow?.contentView as? SceneView)?.frame(angle)
        if !needsAnimation { updateAnimation() }
    }

    /// Is anyone actually looking at this desktop?
    ///
    /// Covering the wallpaper with a browser shouldn't cost a laptop its
    /// battery, so every couple of seconds Vinyl checks what fraction of
    /// each display ordinary windows are hiding and rests the ones nobody
    /// can see. A grid is plenty; exact union maths would buy nothing here.
    func checkCoverage() {
        guard previewWindow == nil, !asleep else { return }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]]
        else { return }
        let ownPID = Int32(ProcessInfo.processInfo.processIdentifier)
        var rects: [CGRect] = []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != ownPID,
                  ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0.05,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width > 40, rect.height > 40 else { continue }
            rects.append(rect)
        }
        var nowCovered: Set<String> = []
        for screen in NSScreen.screens where windows[screen.displayUUID] != nil {
            let frame = CGDisplayBounds(screen.displayID)
            let cols = 36, rows = 22
            var hidden = 0
            for r in 0..<rows {
                for c in 0..<cols {
                    let point = CGPoint(x: frame.minX + frame.width * (CGFloat(c) + 0.5) / CGFloat(cols),
                                        y: frame.minY + frame.height * (CGFloat(r) + 0.5) / CGFloat(rows))
                    if rects.contains(where: { $0.contains(point) }) { hidden += 1 }
                }
            }
            if Double(hidden) / Double(cols * rows) > 0.94 {
                nowCovered.insert(screen.displayUUID)
            }
        }
        if nowCovered != covered {
            let uncovered = covered.subtracting(nowCovered)
            covered = nowCovered
            if !uncovered.isEmpty {
                PlayerController.shared.poll()
                redrawAll()
            }
            updateAnimation()
        }
    }
}
