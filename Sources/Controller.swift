import AppKit

/// A borderless, see-through, click-through window above everything, on every desktop and over
/// full-screen apps.
func makeOverlayWindow(frame: CGRect) -> NSWindow {
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.ignoresMouseEvents = true       // clicks go through to the apps below
    window.level = .screenSaver            // above the menu bar and other windows
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    window.isReleasedWhenClosed = false
    return window
}

/// Owns the ring and halo windows, builds them from the menu choices, and shows agent status.
final class GlowController {
    var onStateChange: ((AgentState) -> Void)?
    private(set) var state: AgentState = .idle
    private var windows: [NSWindow] = []
    private var ring: Ring?
    private var halo: Halo?
    private var pendingIdle: DispatchWorkItem?
    private var wallpaperTimer: Timer?
    private var wallpaperStamp = ""

    /// Builds everything again from the current choices. Plays the welcome sweep.
    func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        ring = nil
        halo = nil
        wallpaperTimer?.invalidate()
        wallpaperTimer = nil
        guard Prefs.isOn, let screen = NSScreen.screens.first else { return }
        let theme = Theme.current(for: screen)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if Prefs.layout.showsRing {
            // Four thin windows (top, right, bottom, left), not one full-screen window: the Mac then
            // only redraws thin bands each frame. Each animating window costs the Mac extra work, so
            // every strip along the top, the ones around the notch included, shares the top window.
            let size = screen.frame.size
            let notch = Halo.cameraNotch(on: screen)?.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
            let ring = Ring(size: size, notch: notch, scale: screen.backingScaleFactor, theme: theme,
                            lapSeconds: Prefs.speed.lapSeconds, alwaysGlow: Prefs.alwaysGlow)
            var bands: [[CALayer]] = []
            var top: [CALayer] = []
            for strip in ring.strips {
                let f = strip.frame
                if f.height < size.height / 2, f.midY > size.height / 2 { top.append(strip) } else { bands.append([strip]) }
            }
            if !top.isEmpty { bands.append(top) }
            for band in bands {
                let f = band.map(\.frame).reduce(band[0].frame) { $0.union($1) }
                let rect = CGRect(x: f.minX.rounded(), y: f.minY.rounded(), width: f.width.rounded(),
                                  height: f.height.rounded())
                let window = makeOverlayWindow(frame: rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY))
                let view = NSView(frame: CGRect(origin: .zero, size: rect.size))
                view.wantsLayer = true
                for strip in band {
                    strip.position = CGPoint(x: strip.position.x - rect.minX, y: strip.position.y - rect.minY)
                    view.layer?.addSublayer(strip)
                }
                window.contentView = view
                windows.append(window)
            }
            self.ring = ring
        }
        if Prefs.layout.showsHalo {
            let halo = Halo(screen: screen, theme: theme)
            windows.append(halo.window)
            self.halo = halo
        }
        windows.forEach { $0.orderFrontRegardless() }
        CATransaction.commit()

        // Keep a lasting status (thinking, waiting) across a rebuild, without replaying flashes.
        // The comet's speed changes only after the welcome sweep, so it does not fade in early.
        if state == .thinking || state == .waiting {
            halo?.show(state)
            let ring = self.ring
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + welcomeSeconds + 1.0) { [weak self] in
                guard let self, self.ring === ring else { return }
                ring?.setCometSpeed(self.state.cometSpeed)
            }
        }
        if Prefs.theme == .wallpaper { watchWallpaper(on: screen) }
    }

    /// Shows a status. Done and error go back to normal after a few seconds; thinking and
    /// waiting stay until the next status, or 15 minutes without one, so a crashed agent never
    /// leaves it stuck. One light serves every agent session: the latest signal wins.
    func show(_ newState: AgentState) {
        let lasting = newState == .thinking || newState == .waiting
        if newState == state, lasting {
            backToIdle(after: 15 * 60)           // still busy: only push the time limit back
            return
        }
        state = newState
        halo?.show(newState)
        ring?.setCometSpeed(newState.cometSpeed)
        switch newState {
        case .waiting: ring?.flash(newState.color!, style: .sweep)
        case .done: ring?.flash(newState.color!, style: .sweep)
        case .error: ring?.flash(newState.color!, style: .double)
        case .idle, .thinking: break
        }
        backToIdle(after: lasting ? 15 * 60 : newState == .idle ? nil : 3.5)
        onStateChange?(newState)
    }

    /// Replaces any pending return to idle with one after `seconds`, or none.
    private func backToIdle(after seconds: Double?) {
        pendingIdle?.cancel()
        pendingIdle = nil
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.show(.idle) }
        pendingIdle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Match wallpaper: looks for a new wallpaper every 10 seconds and rebuilds in its colors.
    private func watchWallpaper(on screen: NSScreen) {
        wallpaperStamp = wallpaperFingerprint(screen)
        wallpaperTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self, let screen = NSScreen.screens.first else { return }
            if self.wallpaperFingerprint(screen) != self.wallpaperStamp { self.rebuild() }
        }
    }

    private func wallpaperFingerprint(_ screen: NSScreen) -> String {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return "" }
        let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return "\(url.path)|\(String(describing: modified))"
    }
}
