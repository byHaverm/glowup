import AppKit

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

    /// A theme from three colors, laid out the same way as the built-in ones.
    static func from(_ c: [NSColor]) -> Theme {
        Theme(base: [c[0], c[1], c[2], c[1], c[0]],
              comet: [c[2], c[1], c[0], c[0].blended(withFraction: 0.65, of: .white) ?? c[0]])
    }

    /// The theme chosen in the menu. Match wallpaper falls back to Ice for a gray wallpaper.
    static func current(for screen: NSScreen) -> Theme {
        switch Prefs.theme {
        case .neon: return .neon
        case .aurora: return .aurora
        case .sunset: return .sunset
        case .ice: return .ice
        case .wallpaper: return wallpaperColors(for: screen).map(Theme.from) ?? .ice
        }
    }
}

/// The color at `t` (0 to 1) along evenly spaced color stops.
func blend(_ stops: [NSColor], at t: CGFloat) -> NSColor {
    let x = min(max(t, 0), 1) * CGFloat(stops.count - 1)
    let i = min(Int(x), stops.count - 2)
    return stops[i].blended(withFraction: x - CGFloat(i), of: stops[i + 1]) ?? stops[i]
}

func hex(_ color: NSColor) -> String {
    let c = color.usingColorSpace(.sRGB) ?? color
    return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255),
                  Int(c.blueComponent * 255))
}

/// The three most vivid hues of the current wallpaper, brightened to neon, or nil for a gray or
/// unreadable one.
/// The wallpaper is shrunk to 48 x 48 and each pixel votes for its hue, weighted so vivid colors
/// count most and grays and blacks hardly at all; the strongest hues at least 30 degrees apart win.
func wallpaperColors(for screen: NSScreen) -> [NSColor]? {
    guard let url = NSWorkspace.shared.desktopImageURL(for: screen),
          let image = NSImage(contentsOf: url),
          let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let side = 48
    guard let ctx = makeContext(width: side, height: side) else { return nil }
    ctx.interpolationQuality = .medium
    ctx.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
    guard let data = ctx.data else { return nil }
    let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)

    var bins = [CGFloat](repeating: 0, count: 36)    // 10 degrees each
    var total: CGFloat = 0
    for i in 0..<(side * side) {
        let color = NSColor(srgbRed: CGFloat(pixels[i * 4]) / 255, green: CGFloat(pixels[i * 4 + 1]) / 255,
                            blue: CGFloat(pixels[i * 4 + 2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        let weight = saturation * saturation * brightness
        bins[min(35, Int(hue * 36))] += weight
        total += weight
    }
    guard total / CGFloat(side * side) > 0.01 else { return nil }

    let smooth = bins.indices.map { bins[($0 + 35) % 36] * 0.5 + bins[$0] + bins[($0 + 1) % 36] * 0.5 }
    var picks: [Int] = []
    for bin in smooth.indices.sorted(by: { smooth[$0] > smooth[$1] }) where smooth[bin] > 0 {
        let farEnough = picks.allSatisfy { let d = abs($0 - bin); return min(d, 36 - d) >= 3 }
        if farEnough { picks.append(bin) }
        if picks.count == 3 { break }
    }
    for offset in [3, 33, 6, 30] where picks.count < 3 {    // too few hues: add neighbours of the first
        let neighbour = (picks[0] + offset) % 36
        if !picks.contains(neighbour) { picks.append(neighbour) }
    }
    return picks.sorted().map { NSColor(hue: (CGFloat($0) + 0.5) / 36, saturation: 0.8, brightness: 1, alpha: 1) }
}
