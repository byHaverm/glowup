import AppKit
import QuartzCore

/// A soft neon glow hugging the camera notch, or a small glowing bracket at the top center on a
/// Mac without one. A still picture in the theme's colors, so it costs the Mac almost nothing.
final class Halo {
    let window: NSWindow
    private static let pad: CGFloat = 28    // room for the glow left, right and below the notch

    init(screen: NSScreen, theme: Theme) {
        let notch = Halo.notchRect(on: screen)
        let frame = CGRect(x: notch.minX - Halo.pad, y: notch.minY - Halo.pad,
                           width: notch.width + 2 * Halo.pad, height: notch.height + Halo.pad)
        window = makeOverlayWindow(frame: frame)
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view

        let glow = CALayer()
        glow.frame = view.bounds
        glow.contents = makeHaloImage(size: frame.size, pad: Halo.pad, scale: screen.backingScaleFactor,
                                      colors: Array(theme.base.prefix(3)))
        glow.contentsGravity = .resize
        glow.opacity = 0.7
        view.layer?.addSublayer(glow)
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
}
