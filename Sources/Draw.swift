import AppKit

// Pictures are drawn once; the animations only slide and fade them, so nothing is redrawn per frame.

func makeContext(width: Int, height: Int) -> CGContext? {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

func alphas(_ values: [CGFloat]) -> CFArray {
    values.map { NSColor(white: 0, alpha: $0).cgColor } as CFArray
}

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

/// Across a ring strip: the bright line at the screen edge (the top of the picture),
/// then a soft neon glow fading out into the screen.
func applyGlowProfile(_ ctx: CGContext, height: Int) {
    let l = lineWidth / glowWidth
    let fade = CGGradient(colorsSpace: ctx.colorSpace, colors: alphas([1, 1, 0.6, 0.3, 0.12, 0]),
                          locations: [0, l, l, l + (1 - l) * 0.15, l + (1 - l) * 0.45, 1])!
    ctx.setBlendMode(.destinationIn)
    ctx.drawLinearGradient(fade, start: CGPoint(x: 0, y: height), end: .zero, options: [])
}

/// The always-on line for one edge, colored by where it sits around the screen.
func makeBaseImage(edge: Edge, perimeter: CGFloat, scale: CGFloat, theme: Theme) -> CGImage? {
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

/// A ring strip in one color, for the status flashes. Stretched to the strip's length.
func makeSolidImage(scale: CGFloat, color: NSColor) -> CGImage? {
    let height = Int((glowWidth * scale).rounded())
    guard let ctx = makeContext(width: 4, height: height) else { return nil }
    ctx.setFillColor(color.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: 4, height: height))
    applyGlowProfile(ctx, height: height)
    return ctx.makeImage()
}

/// A tape with one comet every `period` points: colored from tail to head, almost invisible
/// at the tail, bright at the head, with a short soft edge at the very front.
func makeCometTape(periods: Int, period: CGFloat, scale: CGFloat, theme: Theme) -> CGImage? {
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

/// The halo: a neon outline hugging the notch on its left, bottom and right, with a soft glow
/// around it. `size` is the halo window; the notch fills it except for `pad` on the left, right
/// and bottom.
func makeHaloImage(size: CGSize, pad: CGFloat, scale: CGFloat, colors: [NSColor]) -> CGImage? {
    guard let ctx = makeContext(width: Int(size.width * scale), height: Int(size.height * scale)) else { return nil }
    ctx.scaleBy(x: scale, y: scale)
    let x0 = pad - 1.5, x1 = size.width - pad + 1.5, y0 = pad - 1.5, top = size.height + 2, r: CGFloat = 9
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x0, y: top))
    path.addLine(to: CGPoint(x: x0, y: y0 + r))
    path.addArc(tangent1End: CGPoint(x: x0, y: y0), tangent2End: CGPoint(x: x0 + r, y: y0), radius: r)
    path.addLine(to: CGPoint(x: x1 - r, y: y0))
    path.addArc(tangent1End: CGPoint(x: x1, y: y0), tangent2End: CGPoint(x: x1, y: y0 + r), radius: r)
    path.addLine(to: CGPoint(x: x1, y: top))

    let gradient = CGGradient(colorsSpace: ctx.colorSpace, colors: colors.map { $0.cgColor } as CFArray,
                              locations: colors.indices.map { CGFloat($0) / CGFloat(colors.count - 1) })!
    let glowColor = colors[colors.count / 2].withAlphaComponent(0.95).cgColor
    for (blur, width) in [(CGFloat(16), CGFloat(3)), (CGFloat(6), CGFloat(2))] {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: blur * scale, color: glowColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.addPath(path)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.drawLinearGradient(gradient, start: CGPoint(x: x0, y: 0), end: CGPoint(x: x1, y: 0), options: [])
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
    return ctx.makeImage()
}

/// A soft round spot of light, white in the middle, for the "thinking" scanner.
func makeSpotImage(scale: CGFloat, color: NSColor) -> CGImage? {
    let side = Int(64 * scale)
    guard let ctx = makeContext(width: side, height: side) else { return nil }
    let center = CGPoint(x: side / 2, y: side / 2)
    let gradient = CGGradient(colorsSpace: ctx.colorSpace,
                              colors: [NSColor.white.cgColor, color.withAlphaComponent(0.8).cgColor,
                                       color.withAlphaComponent(0).cgColor] as CFArray,
                              locations: [0, 0.3, 1])!
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                           endRadius: CGFloat(side) / 2, options: [])
    return ctx.makeImage()
}
