import AppKit
import QuartzCore

/// One straight piece of the ring's path, as a strip that runs clockwise.
struct Edge {
    let start: CGPoint       // where this strip begins, going clockwise
    let length: CGFloat
    let angle: CGFloat       // rotation that points the strip clockwise along its piece of path
    let distance: CGFloat    // how far along the path, clockwise from the top left corner, it begins
    var sweep: [(from: CGFloat, to: CGFloat)] = []   // how a sweep from the notch crosses this strip
}

enum FlashStyle { case sweep, double }

/// The ring's path around the screen, clockwise, as straight strips. Screen coordinates have
/// y pointing up, so clockwise is: top to the right, right side downwards, bottom to the left,
/// left side upwards. On a Mac with a notch the top goes around it (down its left side, under
/// it, up its right side) instead of behind the camera, where nobody can see it.
///
/// The bright line sits on the strip's start side and the glow falls to the right of the
/// direction of travel: inside the screen, and outside the notch. Strips that meet a horizontal
/// strip at a corner are shortened or lengthened by the line width, so the lines join without
/// drawing twice or leaving a gap.
///
/// Sweeps start at `origin`, under the middle of the notch (or the top center), and meet at the
/// opposite point of the path.
struct RingPath {
    let edges: [Edge]
    let perimeter: CGFloat
    let origin: CGFloat

    init(size: CGSize, notch: CGRect?) {
        let w = size.width, h = size.height, lw = lineWidth
        var edges: [Edge] = []
        var top: CGFloat                                       // length of the top part of the path
        if let n = notch, n.minX > 0, n.maxX < w, n.minY < h {
            let nh = h - n.minY
            edges.append(Edge(start: CGPoint(x: 0, y: h), length: n.minX, angle: 0, distance: 0))
            edges.append(Edge(start: CGPoint(x: n.minX, y: h - lw), length: nh, angle: -.pi / 2,
                              distance: n.minX + lw))
            edges.append(Edge(start: CGPoint(x: n.minX, y: n.minY), length: n.width, angle: 0,
                              distance: n.minX + nh))
            edges.append(Edge(start: CGPoint(x: n.maxX, y: n.minY - lw), length: nh, angle: .pi / 2,
                              distance: n.minX + nh + n.width - lw))
            edges.append(Edge(start: CGPoint(x: n.maxX, y: h), length: w - n.maxX, angle: 0,
                              distance: n.minX + 2 * nh + n.width))
            top = w + 2 * nh
            origin = n.minX + nh + n.width / 2
        } else {
            edges.append(Edge(start: CGPoint(x: 0, y: h), length: w, angle: 0, distance: 0))
            top = w
            origin = w / 2
        }
        edges.append(Edge(start: CGPoint(x: w, y: h - lw), length: h - 2 * lw, angle: -.pi / 2, distance: top + lw))
        edges.append(Edge(start: CGPoint(x: w, y: 0), length: w, angle: .pi, distance: top + h))
        edges.append(Edge(start: CGPoint(x: 0, y: lw), length: h - 2 * lw, angle: .pi / 2,
                          distance: top + h + w + lw))
        perimeter = top + 2 * h + w

        // Split each strip where the sweep starts or meets itself; each piece then grows from
        // its end nearer the start towards the other end.
        let p = perimeter, o = origin
        edges = edges.map { edge in
            var cuts: [CGFloat] = [0, edge.length]
            for point in [o, o + p / 2] {
                var x = (point - edge.distance).truncatingRemainder(dividingBy: p)
                if x < 0 { x += p }
                if x > 0, x < edge.length { cuts.append(x) }
            }
            cuts.sort()
            var edge = edge
            edge.sweep = zip(cuts, cuts.dropFirst()).map { a, b in
                RingPath.fromOrigin(edge.distance + a, origin: o, perimeter: p)
                    <= RingPath.fromOrigin(edge.distance + b, origin: o, perimeter: p) ? (a, b) : (b, a)
            }
            return edge
        }
        self.edges = edges
    }

    /// Distance along the path from the sweep's start to a point, the short way round.
    static func fromOrigin(_ s: CGFloat, origin: CGFloat, perimeter: CGFloat) -> CGFloat {
        var d = (s - origin).truncatingRemainder(dividingBy: perimeter)
        if d < 0 { d += perimeter }
        return min(d, perimeter - d)
    }

    /// A mask that reveals a strip the way a sweep from the notch crosses it: pieces grow outwards
    /// from the start, each starting when the sweep reaches it. A mask costs extra work every
    /// frame, so callers remove it once the sweep is done.
    func sweepMask(for edge: Edge, start: CFTimeInterval, seconds: Double) -> CALayer {
        let sweepSpeed = perimeter / 2 / CGFloat(seconds)           // each head covers half the path
        let reveal = CALayer()
        reveal.frame = CGRect(x: 0, y: 0, width: edge.length, height: glowWidth)
        for part in edge.sweep {
            let length = abs(part.to - part.from)
            let piece = CALayer()
            piece.backgroundColor = NSColor.black.cgColor
            piece.anchorPoint = CGPoint(x: part.to > part.from ? 0 : 1, y: 0)
            piece.bounds = CGRect(x: 0, y: 0, width: length, height: glowWidth)
            piece.position = CGPoint(x: part.from, y: 0)
            let reach = RingPath.fromOrigin(edge.distance + part.from, origin: origin, perimeter: perimeter)
            let grow = animation("bounds.size.width", from: 0, to: length, begin: start + Double(reach / sweepSpeed),
                                 duration: Double(length / sweepSpeed))
            grow.fillMode = .backwards
            piece.add(grow, forKey: "sweep")
            reveal.addSublayer(piece)
        }
        return reveal
    }
}

/// The ring: one strip per straight piece of the path, each with the always-on line that breathes
/// and a comet tape that slides. With "Always glow" the line stays bright and there is no comet.
/// Kept as an object so status effects can be added while it runs.
final class Ring {
    let strips: [CALayer]
    private let path: RingPath
    private let cometBoxes: [CALayer]
    private let scale: CGFloat
    private var cometSpeed: Float = 1

    /// `notch` is the camera notch in screen-local coordinates, or nil when there is none.
    init(size: CGSize, notch: CGRect?, scale: CGFloat, theme: Theme, lapSeconds: Double, alwaysGlow: Bool) {
        self.scale = scale
        let path = RingPath(size: size, notch: notch)
        self.path = path
        let perimeter = path.perimeter
        let period = perimeter / CGFloat(comets)
        let speed = perimeter / CGFloat(lapSeconds)              // comet, points per second
        // Shared, so all strips stay in step. A moment ahead, so the welcome sweep is not half over
        // by the time the pictures are drawn and the windows are on screen; until then everything
        // is hidden (the sweep pieces and the comet hold their starting values).
        let start = CACurrentMediaTime() + 0.25

        let cometSize = min(cometLength, period)              // a comet never overlaps the next one
        let cometImage = alwaysGlow ? nil : makeCometImage(length: cometSize, scale: scale, theme: theme)

        var strips: [CALayer] = [], boxes: [CALayer] = [], bases: [CALayer] = []
        for edge in path.edges {
            // A strip the length of the edge, glowWidth deep, hanging below its start point,
            // then rotated so it runs clockwise with the glow on the inside of the screen.
            let strip = CALayer()
            strip.anchorPoint = CGPoint(x: 0, y: 1)
            strip.bounds = CGRect(x: 0, y: 0, width: edge.length, height: glowWidth)
            strip.position = edge.start
            strip.setAffineTransform(CGAffineTransform(rotationAngle: edge.angle))
            strip.masksToBounds = true

            // The always-on line: full brightness during the welcome sweep, then it settles
            // and breathes, or with "Always glow" stays at steadyBrightness.
            let rest = alwaysGlow ? steadyBrightness : breathHigh
            let base = CALayer()
            base.frame = strip.bounds
            base.contents = makeBaseImage(edge: edge, perimeter: perimeter, scale: scale, theme: theme)
            base.contentsGravity = .resize
            base.opacity = rest
            let settleAt = welcomeSeconds + 0.2, settled = welcomeSeconds + 1.2
            let intro = CAKeyframeAnimation(keyPath: "opacity")
            intro.values = [1, 1, rest]
            intro.keyTimes = [0, NSNumber(value: settleAt / settled), 1]
            intro.beginTime = start
            intro.duration = settled
            intro.fillMode = .both
            intro.isRemovedOnCompletion = false
            intro.preferredFrameRateRange = CAFrameRateRange(minimum: framesPerSecond, maximum: framesPerSecond,
                                                             preferred: framesPerSecond)
            base.add(intro, forKey: "intro")
            if !alwaysGlow {
                let breathe = animation("opacity", from: breathHigh, to: breathLow, begin: start + settled,
                                        duration: breathSeconds / 2)
                breathe.autoreverses = true
                breathe.repeatCount = .infinity
                breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                base.add(breathe, forKey: "breathe")
            }
            base.mask = path.sweepMask(for: edge, start: start, seconds: welcomeSeconds)
            strip.addSublayer(base)
            bases.append(base)
            strips.append(strip)
            if alwaysGlow { continue }   // a still ring: no comet, so nothing moves

            // The comet: a tape long enough to cover the edge while sliding one full period, with
            // one comet every period. It slides forward one period per loop and jumps back, which
            // looks seamless because the tape repeats. Each edge starts where the previous one ends.
            let cometBox = CALayer()
            cometBox.frame = strip.bounds
            let fadeIn = animation("opacity", from: 0, to: 1, begin: start + welcomeSeconds, duration: 1)
            fadeIn.fillMode = .backwards
            cometBox.add(fadeIn, forKey: "fadeIn")

            let periods = Int((edge.length / period).rounded(.up)) + 1
            let tape = CALayer()
            tape.anchorPoint = .zero
            tape.bounds = CGRect(x: 0, y: 0, width: period * CGFloat(periods), height: glowWidth)
            for p in 0..<periods {
                let comet = CALayer()
                comet.frame = CGRect(x: CGFloat(p) * period, y: 0, width: cometSize, height: glowWidth)
                comet.contents = cometImage
                comet.contentsGravity = .resize
                tape.addSublayer(comet)
            }
            tape.position = CGPoint(x: -period, y: 0)
            let slide = animation("position.x", from: -period, to: 0, begin: start, duration: Double(period / speed))
            slide.repeatCount = .infinity
            let phase = (period - edge.distance.truncatingRemainder(dividingBy: period))
                .truncatingRemainder(dividingBy: period)
            slide.timeOffset = Double(phase / speed)
            tape.add(slide, forKey: "flow")
            cometBox.addSublayer(tape)
            strip.addSublayer(cometBox)
            boxes.append(cometBox)
        }
        self.strips = strips
        cometBoxes = boxes

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + welcomeSeconds + 0.3) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bases.forEach { $0.mask = nil }
            CATransaction.commit()
        }
    }

    /// Lights the whole ring in one color for a moment: a sweep from the notch down both sides
    /// that fades out, or two quick flashes.
    func flash(_ color: NSColor, style: FlashStyle) {
        let start = CACurrentMediaTime() + 0.05
        let seconds = style == .sweep ? 2.2 : 1.2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (edge, strip) in zip(path.edges, strips) {
            let overlay = CALayer()
            overlay.frame = strip.bounds
            overlay.contents = makeSolidImage(scale: scale, color: color)
            overlay.contentsGravity = .resize
            overlay.opacity = 0
            let light = CAKeyframeAnimation(keyPath: "opacity")
            switch style {
            case .sweep:
                overlay.mask = path.sweepMask(for: edge, start: start, seconds: 0.9)
                light.values = [1, 1, 0]
                light.keyTimes = [0, 0.55, 1]
            case .double:
                light.values = [0, 0.95, 0, 0.95, 0]
                light.keyTimes = [0, 0.15, 0.45, 0.6, 1]
            }
            light.beginTime = start
            light.duration = seconds
            light.fillMode = .both
            light.isRemovedOnCompletion = false
            light.preferredFrameRateRange = CAFrameRateRange(minimum: framesPerSecond, maximum: framesPerSecond,
                                                             preferred: framesPerSecond)
            overlay.add(light, forKey: "flash")
            strip.addSublayer(overlay)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 + seconds + 0.3) { overlay.removeFromSuperlayer() }
        }
        CATransaction.commit()
    }

    /// Changes how fast the comet runs without a jump: each comet keeps its place and carries on
    /// at the new speed, on every strip at the same moment.
    func setCometSpeed(_ newSpeed: Float) {
        guard newSpeed != cometSpeed else { return }
        cometSpeed = newSpeed
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for box in cometBoxes {
            let local = box.convertTime(now, from: nil)
            box.beginTime = box.superlayer?.convertTime(now, from: nil) ?? now
            box.timeOffset = local
            box.speed = newSpeed
        }
        CATransaction.commit()
    }
}
