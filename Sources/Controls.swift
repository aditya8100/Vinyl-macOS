import AppKit
import Foundation

/// Transport on the desktop itself, in its own small window.
///
/// The scene window ignores the mouse completely, so the controls can't live
/// in it. This one sits just above the desktop icons — clickable, but still
/// below every ordinary window, so a browser covers it the way it covers the
/// rest of your background.
final class ControlsWindow: NSWindow {
    init(screen: NSScreen) {
        let u = unit(screen.frame.size)
        let size = NSSize(width: 252 * u, height: 42 * u)
        let frame = NSRect(x: screen.frame.minX + 50 * u,
                           y: screen.frame.minY + 20 * u,
                           width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.borderless],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        hasShadow = false
        backgroundColor = .clear
        isOpaque = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        contentView = ControlsView(frame: NSRect(origin: .zero, size: size))
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(on screen: NSScreen) {
        let u = unit(screen.frame.size)
        setFrame(NSRect(x: screen.frame.minX + 50 * u, y: screen.frame.minY + 20 * u,
                        width: 252 * u, height: 42 * u), display: true)
        (contentView as? ControlsView)?.relayout()
    }
}

final class ControlsView: NSView {
    private var buttons: [String: NSButton] = [:]
    private var tracking: NSTrackingArea?
    private var hovered = false

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let order = ["shuffle", "previous", "play", "next", "repeat"]
        let width = frameRect.width / CGFloat(order.count)
        for (i, name) in order.enumerated() {
            let button = NSButton(frame: NSRect(x: CGFloat(i) * width, y: 4,
                                                width: width, height: frameRect.height - 8))
            button.isBordered = false
            button.bezelStyle = .inline
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(pressed(_:))
            button.identifier = NSUserInterfaceItemIdentifier(name)
            button.focusRingType = .none
            addSubview(button)
            buttons[name] = button
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways],
                                  owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        // No pill and no panel. The icons sit straight on the desk in the
        // same cream as the track title above them, so they read as part of
        // that block rather than a widget floating over it. Hovering only
        // brings them up to full strength.
        alphaValue = hovered ? 1.0 : 0.82
    }

    func relayout() {
        let order = ["shuffle", "previous", "play", "next", "repeat"]
        let width = bounds.width / CGFloat(order.count)
        for (i, name) in order.enumerated() {
            buttons[name]?.frame = NSRect(x: CGFloat(i) * width, y: 0,
                                          width: width, height: bounds.height)
        }
        refresh()
    }

    /// Icons and tints follow the player that's actually on, including
    /// whether shuffle and repeat are engaged.
    func refresh() {
        let p = PlayerController.shared
        let hasTrack = p.playback.track != nil
        let cream = NS(0xFFF1DC)
        let u = bounds.height / 42
        let amber = NS(0xFFBE78)
        func set(_ name: String, _ symbol: String, _ size: CGFloat,
                 tint: NSColor = NS(0xFFF1DC), tip: String) {
            guard let button = buttons[name] else { return }
            let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
                .withSymbolConfiguration(config)
            button.contentTintColor = tint
            button.toolTip = tip
            button.isEnabled = hasTrack
            button.alphaValue = hasTrack ? 1 : 0.35
            button.wantsLayer = true
            button.layer?.shadowColor = NSColor.black.cgColor
            button.layer?.shadowOpacity = 0.55
            button.layer?.shadowRadius = 4
            button.layer?.shadowOffset = NSSize(width: 0, height: -1.5)
        }
        set("shuffle", "shuffle", 14 * u, tint: p.playback.shuffle ? amber : cream,
            tip: p.playback.shuffle ? "Shuffle on" : "Shuffle off")
        set("previous", "backward.fill", 16 * u, tip: "Previous track")
        set("play", p.playback.isPlaying ? "pause.fill" : "play.fill", 20 * u,
            tip: p.playback.isPlaying ? "Pause" : "Play")
        set("next", "forward.fill", 16 * u, tip: "Next track")
        set("repeat", p.playback.repeatMode == .one ? "repeat.1" : "repeat", 14 * u,
            tint: p.playback.repeatMode == .off ? cream : amber,
            tip: "Repeat: \(p.playback.repeatMode.title)")
        needsDisplay = true
    }

    @objc private func pressed(_ sender: NSButton) {
        let p = PlayerController.shared
        switch sender.identifier?.rawValue {
        case "play": p.send("playpause")
        case "next": p.send("next track")
        case "previous": p.send("previous track")
        case "shuffle": p.toggleShuffle()
        case "repeat": p.cycleRepeat()
        default: break
        }
        // The player announces its own change, but a poll shortly after keeps
        // the icons honest even when it doesn't.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            PlayerController.shared.poll()
            self?.refresh()
        }
    }
}
