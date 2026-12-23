import AppKit
import QuartzCore

/// A soft neon glow hugging the camera notch, or a small glowing bracket at the top center on a
/// Mac without one. Steady at rest; it shows what an AI agent is doing.
final class Halo {
    let window: NSWindow
    private let glow = CALayer()
    private let spot = CALayer()            // the light that sweeps under the notch while thinking
    private let size: CGSize
    private let images: [AgentState: CGImage]
    private static let pad: CGFloat = 28    // room for the glow left, right and below the notch

    init(screen: NSScreen, theme: Theme) {
        let notch = Halo.notchRect(on: screen)
        let frame = CGRect(x: notch.minX - Halo.pad, y: notch.minY - Halo.pad,
                           width: notch.width + 2 * Halo.pad, height: notch.height + Halo.pad)
        size = frame.size
        let scale = screen.backingScaleFactor

        func picture(_ colors: [NSColor]) -> CGImage? {
            makeHaloImage(size: frame.size, pad: Halo.pad, scale: scale, colors: colors)
        }
        let themed = picture(Array(theme.base.prefix(3)))
        var images: [AgentState: CGImage] = [:]
        images[.idle] = themed
        images[.thinking] = themed
        for state in [AgentState.waiting, .done, .error] {
            if let color = state.color { images[state] = picture([color, color]) }
        }
        self.images = images

        window = makeOverlayWindow(frame: frame)
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view

        glow.frame = view.bounds
        glow.contentsGravity = .resize
        view.layer?.addSublayer(glow)

        spot.bounds = CGRect(x: 0, y: 0, width: 72, height: 20)
        spot.position = CGPoint(x: Halo.pad, y: Halo.pad - 1.5)
        spot.contents = makeSpotImage(scale: scale, color: theme.comet.last ?? .white)
        spot.contentsGravity = .resize
        spot.opacity = 0
        view.layer?.addSublayer(spot)

        show(.idle)
    }

    /// The camera notch, in screen coordinates: the gap between the two menu bar areas beside it.
    /// Nil on a Mac without one.
    static func cameraNotch(on screen: NSScreen) -> CGRect? {
        let f = screen.frame
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return nil }
        let height = max(left.height, screen.safeAreaInsets.top)
        let minX = f.minX + left.width, maxX = f.maxX - right.width
        return maxX > minX ? CGRect(x: minX, y: f.maxY - height, width: maxX - minX, height: height) : nil
    }

    /// Where the halo goes: around the notch, or a small bracket at the top center without one.
    static func notchRect(on screen: NSScreen) -> CGRect {
        let f = screen.frame
        return cameraNotch(on: screen) ?? CGRect(x: f.midX - 90, y: f.maxY - 24, width: 180, height: 24)
    }

    /// Idle is a steady glow in the theme's colors (the ring already breathes, and a still picture
    /// costs the Mac almost nothing). Thinking breathes while a light sweeps back and forth under
    /// the notch. Waiting pulses amber, done glows green, error flickers red.
    func show(_ state: AgentState) {
        let pulse: (low: Float, high: Float, seconds: Double)?
        switch state {
        case .idle: pulse = nil
        case .thinking: pulse = (0.55, 1, 1.6)
        case .waiting: pulse = (0.25, 1, 0.9)
        case .done: pulse = (0.6, 1, 0.5)
        case .error: pulse = (0.2, 1, 0.25)
        }
        let now = CACurrentMediaTime()
        glow.removeAllAnimations()
        spot.removeAllAnimations()
        glow.contents = images[state]           // a short crossfade to the new color
        glow.opacity = pulse?.high ?? 0.7
        if let pulse {
            let breathe = animation("opacity", from: pulse.high, to: pulse.low, begin: now, duration: pulse.seconds / 2)
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glow.add(breathe, forKey: "breathe")
        }

        if state == .thinking {
            spot.opacity = 1
            let scan = animation("position.x", from: Halo.pad + 14, to: size.width - Halo.pad - 14,
                                 begin: now, duration: 1.1)
            scan.autoreverses = true
            scan.repeatCount = .infinity
            scan.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            spot.add(scan, forKey: "scan")
        } else {
            spot.opacity = 0
        }
    }
}
