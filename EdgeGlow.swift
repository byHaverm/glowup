// Edge Glow: car-style ambient light around the edges of the Mac screen.
// A dim neon line breathes all the way around, a bright comet with a soft tail chases over it,
// and a welcome sweep runs from the notch down both sides when it starts or the screen wakes.
//
// Start and stop it with:  ./glow.sh start   ./glow.sh stop
// After changing a setting: ./glow.sh restart

import AppKit
import QuartzCore

// MARK: - Settings

let theme = Theme.neon             // .neon, .aurora, .sunset or .ice
let lapSeconds: Double = 8         // seconds for the comet to go once around the screen (bigger = slower)
let comets = 1                     // how many comets chase each other around the screen
let cometLength: CGFloat = 420     // length of a comet including its fading tail, in points
let lineWidth: CGFloat = 3         // the bright neon line at the very edge, in points
let glowWidth: CGFloat = 30        // how far the soft glow reaches into the screen, in points
let breathLow: Float = 0.15        // the always-on line breathes between these two brightnesses
let breathHigh: Float = 0.45
let breathSeconds: Double = 5      // one full breath, in and out
let welcomeSeconds: Double = 1.4   // the opening sweep from the notch down both sides
let framesPerSecond: Float = 60    // 60 keeps the comet smooth; 30 saves battery

// MARK: - Themes

struct Theme {
    let base: [NSColor]    // colors around the screen; first and last match so the loop joins up
    let comet: [NSColor]   // colors from the comet's tail to its head

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    static let neon = Theme(
        base: [rgb(1, 0.18, 0.6), rgb(0.55, 0.2, 1), rgb(0, 0.85, 1), rgb(0.55, 0.2, 1), rgb(1, 0.18, 0.6)],
        comet: [rgb(0, 0.85, 1), rgb(0.55, 0.2, 1), rgb(1, 0.18, 0.6), rgb(1, 0.8, 0.92)])
    static let aurora = Theme(
        base: [rgb(0.1, 1, 0.55), rgb(0, 0.8, 0.8), rgb(0.55, 0.3, 1), rgb(0, 0.8, 0.8), rgb(0.1, 1, 0.55)],
        comet: [rgb(0.55, 0.3, 1), rgb(0, 0.8, 0.8), rgb(0.1, 1, 0.55), rgb(0.85, 1, 0.9)])
    static let sunset = Theme(
        base: [rgb(1, 0.5, 0.1), rgb(1, 0.2, 0.55), rgb(0.6, 0.2, 0.9), rgb(1, 0.2, 0.55), rgb(1, 0.5, 0.1)],
        comet: [rgb(0.6, 0.2, 0.9), rgb(1, 0.2, 0.55), rgb(1, 0.5, 0.1), rgb(1, 0.88, 0.65)])
    static let ice = Theme(
        base: [rgb(0.75, 0.9, 1), rgb(0.2, 0.5, 1), rgb(0.3, 0.9, 1), rgb(0.2, 0.5, 1), rgb(0.75, 0.9, 1)],
        comet: [rgb(0.2, 0.5, 1), rgb(0.3, 0.9, 1), rgb(0.95, 0.98, 1)])
}

/// The color at `t` (0 to 1) along evenly spaced color stops.
func blend(_ stops: [NSColor], at t: CGFloat) -> NSColor {
    let x = min(max(t, 0), 1) * CGFloat(stops.count - 1)
    let i = min(Int(x), stops.count - 2)
    return stops[i].blended(withFraction: x - CGFloat(i), of: stops[i + 1]) ?? stops[i]
}

// MARK: - Pictures (drawn once; the animations only slide and fade them)

func makeContext(width: Int, height: Int) -> CGContext? {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

func alphas(_ values: [CGFloat]) -> CFArray {
    values.map { NSColor(white: 0, alpha: $0).cgColor } as CFArray
}

/// Across the strip: the bright line at the screen edge (the top of the picture),
/// then a soft neon glow fading out into the screen.
func applyGlowProfile(_ ctx: CGContext, height: Int) {
    let l = lineWidth / glowWidth
    let fade = CGGradient(colorsSpace: ctx.colorSpace, colors: alphas([1, 1, 0.6, 0.3, 0.12, 0]),
                          locations: [0, l, l, l + (1 - l) * 0.15, l + (1 - l) * 0.45, 1])!
    ctx.setBlendMode(.destinationIn)
    ctx.drawLinearGradient(fade, start: CGPoint(x: 0, y: height), end: .zero, options: [])
}

/// The always-on line for one edge, colored by where it sits around the screen.
func makeBaseImage(edge: Edge, perimeter: CGFloat, scale: CGFloat) -> CGImage? {
    let width = max(1, Int(edge.length.rounded()))
    let height = Int((glowWidth * scale).rounded())
    guard let ctx = makeContext(width: width, height: height) else { return nil }
    let samples = 48
    let colors = (0...samples).map { i -> CGColor in
        let s = edge.distance + edge.length * CGFloat(i) / CGFloat(samples)
        return blend(theme.base, at: (s / perimeter).truncatingRemainder(dividingBy: 1)).cgColor
    }
    let gradient = CGGradient(colorsSpace: ctx.colorSpace, colors: colors as CFArray,
                              locations: (0...samples).map { CGFloat($0) / CGFloat(samples) })!
    ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: 0), options: [])
    applyGlowProfile(ctx, height: height)
    return ctx.makeImage()
}

/// A tape with one comet every `period` points: colored from tail to head, almost invisible
/// at the tail, bright at the head, with a short soft edge at the very front.
func makeCometTape(periods: Int, period: CGFloat, scale: CGFloat) -> CGImage? {
    let length = period * CGFloat(periods)
    let pixelsPerPoint = min(1, 16_384 / length)        // stay under the largest picture the GPU takes
    let width = Int((length * pixelsPerPoint).rounded())
    let height = Int((glowWidth * scale).rounded())
    guard let ctx = makeContext(width: width, height: height) else { return nil }

    let colors = CGGradient(colorsSpace: ctx.colorSpace, colors: theme.comet.map { $0.cgColor } as CFArray,
                            locations: theme.comet.indices.map { CGFloat($0) / CGFloat(theme.comet.count - 1) })!
    let comet = min(cometLength, period)                // a comet never overlaps the next one
    let head = 1 - min(0.05, 6 / comet)
    let tail = CGGradient(colorsSpace: ctx.colorSpace, colors: alphas([0, 0.08, 0.35, 1, 1, 0]),
                          locations: [0, 0.3, 0.65, 0.93, head, 1])!
    let cometPixels = comet * pixelsPerPoint
    for p in 0..<periods {
        let x0 = CGFloat(p) * period * pixelsPerPoint
        ctx.saveGState()
        ctx.clip(to: CGRect(x: x0, y: 0, width: cometPixels, height: CGFloat(height)))
        ctx.drawLinearGradient(colors, start: CGPoint(x: x0, y: 0), end: CGPoint(x: x0 + cometPixels, y: 0), options: [])
        ctx.setBlendMode(.destinationIn)
        ctx.drawLinearGradient(tail, start: CGPoint(x: x0, y: 0), end: CGPoint(x: x0 + cometPixels, y: 0), options: [])
        ctx.restoreGState()
    }
    applyGlowProfile(ctx, height: height)
    return ctx.makeImage()
}

// MARK: - Animations

func animation(_ keyPath: String, from: Any, to: Any, begin: CFTimeInterval, duration: CFTimeInterval) -> CABasicAnimation {
    let a = CABasicAnimation(keyPath: keyPath)
    a.fromValue = from
    a.toValue = to
    a.beginTime = begin
    a.duration = duration
    a.timingFunction = CAMediaTimingFunction(name: .linear)
    a.isRemovedOnCompletion = false
    a.preferredFrameRateRange = CAFrameRateRange(minimum: framesPerSecond, maximum: framesPerSecond,
                                                 preferred: framesPerSecond)
    return a
}

// MARK: - Edges

struct Edge {
    let start: CGPoint       // where this strip begins, going clockwise
    let length: CGFloat
    let angle: CGFloat       // rotation that points the strip clockwise along this edge
    let distance: CGFloat    // how far along the screen's edge, clockwise from top left, it begins
    let sweep: [(from: CGFloat, to: CGFloat)]   // how the welcome sweep crosses this strip
}

/// Four strips, one per edge, positioned in screen coordinates, with all their animations.
func makeStrips(size: CGSize, scale: CGFloat) -> [CALayer] {
    let w = size.width, h = size.height
    // Screen coordinates have y pointing up, so clockwise is: top to the right,
    // right side downwards, bottom to the left, left side upwards. The side strips start
    // just past the top and bottom lines, so the bright lines never draw twice at a corner.
    // The welcome sweep starts at the top center and meets itself at the bottom center.
    let side = h - 2 * lineWidth
    let edges = [
        Edge(start: CGPoint(x: 0, y: h), length: w, angle: 0, distance: 0,
             sweep: [(w / 2, 0), (w / 2, w)]),
        Edge(start: CGPoint(x: w, y: h - lineWidth), length: side, angle: -.pi / 2, distance: w + lineWidth,
             sweep: [(0, side)]),
        Edge(start: CGPoint(x: w, y: 0), length: w, angle: .pi, distance: w + h,
             sweep: [(0, w / 2), (w, w / 2)]),
        Edge(start: CGPoint(x: 0, y: lineWidth), length: side, angle: .pi / 2, distance: 2 * w + h + lineWidth,
             sweep: [(side, 0)]),
    ]
    let perimeter = 2 * (w + h)
    let period = perimeter / CGFloat(comets)
    let speed = perimeter / CGFloat(lapSeconds)              // comet, points per second
    let sweepSpeed = (w + h) / CGFloat(welcomeSeconds)       // each sweep head covers half the screen
    // Shared, so all four stay in step. A moment ahead, so the sweep is not half over by the
    // time the pictures are drawn and the windows are on screen; until then everything is
    // hidden (the sweep pieces and the comet hold their starting values).
    let start = CACurrentMediaTime() + 0.25

    /// Distance along the edge from the top center to a point, the short way round.
    func fromTopCenter(_ s: CGFloat) -> CGFloat {
        var d = (s - w / 2).truncatingRemainder(dividingBy: perimeter)
        if d < 0 { d += perimeter }
        return min(d, perimeter - d)
    }

    var strips: [CALayer] = []
    var bases: [CALayer] = []
    for edge in edges {
        // A strip the length of the edge, glowWidth deep, hanging below its start point,
        // then rotated so it runs clockwise with the glow on the inside of the screen.
        let strip = CALayer()
        strip.anchorPoint = CGPoint(x: 0, y: 1)
        strip.bounds = CGRect(x: 0, y: 0, width: edge.length, height: glowWidth)
        strip.position = edge.start
        strip.setAffineTransform(CGAffineTransform(rotationAngle: edge.angle))
        strip.masksToBounds = true

        // The always-on line: full brightness during the welcome sweep, then it settles
        // and breathes.
        let base = CALayer()
        base.frame = strip.bounds
        base.contents = makeBaseImage(edge: edge, perimeter: perimeter, scale: scale)
        base.contentsGravity = .resize
        base.opacity = breathHigh
        let settleAt = welcomeSeconds + 0.2, settled = welcomeSeconds + 1.2
        let intro = CAKeyframeAnimation(keyPath: "opacity")
        intro.values = [1, 1, breathHigh]
        intro.keyTimes = [0, NSNumber(value: settleAt / settled), 1]
        intro.beginTime = start
        intro.duration = settled
        intro.fillMode = .both
        intro.isRemovedOnCompletion = false
        intro.preferredFrameRateRange = CAFrameRateRange(minimum: framesPerSecond, maximum: framesPerSecond,
                                                         preferred: framesPerSecond)
        base.add(intro, forKey: "intro")
        let breathe = animation("opacity", from: breathHigh, to: breathLow, begin: start + settled,
                                duration: breathSeconds / 2)
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        base.add(breathe, forKey: "breathe")

        // The welcome sweep reveals the line from the top center outwards. The reveal is a
        // mask, which costs extra work every frame, so it is removed once the sweep is done.
        let reveal = CALayer()
        reveal.frame = strip.bounds
        for part in edge.sweep {
            let length = abs(part.to - part.from)
            let piece = CALayer()
            piece.backgroundColor = NSColor.black.cgColor
            piece.anchorPoint = CGPoint(x: part.to > part.from ? 0 : 1, y: 0)
            piece.bounds = CGRect(x: 0, y: 0, width: length, height: glowWidth)
            piece.position = CGPoint(x: part.from, y: 0)
            let grow = animation("bounds.size.width", from: 0, to: length,
                                 begin: start + Double(fromTopCenter(edge.distance + part.from) / sweepSpeed),
                                 duration: Double(length / sweepSpeed))
            grow.fillMode = .backwards
            piece.add(grow, forKey: "sweep")
            reveal.addSublayer(piece)
        }
        base.mask = reveal
        strip.addSublayer(base)
        bases.append(base)

        // The comet: a tape long enough to cover the edge while sliding one full period.
        // It slides forward one period per loop and jumps back, which looks seamless because
        // the tape repeats. Each edge starts where the previous one ends.
        let cometBox = CALayer()
        cometBox.frame = strip.bounds
        let fadeIn = animation("opacity", from: 0, to: 1, begin: start + welcomeSeconds, duration: 1)
        fadeIn.fillMode = .backwards
        cometBox.add(fadeIn, forKey: "fadeIn")

        let periods = Int((edge.length / period).rounded(.up)) + 1
        let tape = CALayer()
        tape.anchorPoint = .zero
        tape.bounds = CGRect(x: 0, y: 0, width: period * CGFloat(periods), height: glowWidth)
        tape.contents = makeCometTape(periods: periods, period: period, scale: scale)
        tape.contentsGravity = .resize
        tape.position = CGPoint(x: -period, y: 0)
        let slide = animation("position.x", from: -period, to: 0, begin: start, duration: Double(period / speed))
        slide.repeatCount = .infinity
        let phase = (period - edge.distance.truncatingRemainder(dividingBy: period))
            .truncatingRemainder(dividingBy: period)
        slide.timeOffset = Double(phase / speed)
        tape.add(slide, forKey: "flow")
        cometBox.addSublayer(tape)
        strip.addSublayer(cometBox)

        strips.append(strip)
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + welcomeSeconds + 0.3) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bases.forEach { $0.mask = nil }
        CATransaction.commit()
    }
    return strips
}

// MARK: - Windows

var windows: [NSWindow] = []

/// One thin window per edge, not one full-screen window: the Mac then only has to redraw the
/// four thin strips each frame. Rebuilt when the screen wakes or the Mac is unlocked (which
/// replays the welcome sweep; the lock screen covers a sweep played at wake) or the screen
/// size changes.
func buildWindows() {
    windows.forEach { $0.orderOut(nil) }
    windows.removeAll()
    guard let screen = NSScreen.screens.first else { return }

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for strip in makeStrips(size: screen.frame.size, scale: screen.backingScaleFactor) {
        let f = strip.frame
        let rect = CGRect(x: f.minX.rounded(), y: f.minY.rounded(), width: f.width.rounded(), height: f.height.rounded())
        strip.position = CGPoint(x: strip.position.x - rect.minX, y: strip.position.y - rect.minY)

        let window = NSWindow(contentRect: rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true       // clicks go through to the apps below
        window.level = .screenSaver            // above the menu bar and other windows
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false

        let view = NSView(frame: CGRect(origin: .zero, size: rect.size))
        view.wantsLayer = true
        view.layer?.addSublayer(strip)
        window.contentView = view
        window.orderFrontRegardless()
        windows.append(window)
    }
    CATransaction.commit()
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // no Dock icon, no menu

guard !NSScreen.screens.isEmpty else {
    FileHandle.standardError.write("No screen found\n".data(using: .utf8)!)
    exit(1)
}

buildWindows()
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                                  object: nil, queue: .main) { _ in buildWindows() }
DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"),
                                                    object: nil, queue: .main) { _ in buildWindows() }
NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                       object: nil, queue: .main) { _ in buildWindows() }
app.run()
