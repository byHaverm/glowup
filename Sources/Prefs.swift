import Foundation

// MARK: - Look (tune the light here, then ./glow.sh restart)

let comets = 1                     // how many comets chase each other around the screen
let cometLength: CGFloat = 420     // length of a comet including its fading tail, in points
let lineWidth: CGFloat = 3         // the bright neon line at the very edge, in points
let glowWidth: CGFloat = 30        // how far the soft glow reaches into the screen, in points
let breathLow: Float = 0.15        // the always-on line breathes between these two brightnesses
let breathHigh: Float = 0.45
let breathSeconds: Double = 5      // one full breath, in and out
let steadyBrightness: Float = 1    // the line's brightness when "Always glow" is on (nothing moves)
let welcomeSeconds: Double = 1.4   // the opening sweep from the notch down both sides
let framesPerSecond: Float = 60    // 60 keeps the comet smooth; 30 saves battery

// MARK: - Choices made in the menu, remembered between runs

enum ThemeChoice: String, CaseIterable {
    case neon, aurora, sunset, ice, wallpaper

    var title: String {
        switch self {
        case .neon: return "Neon"
        case .aurora: return "Aurora"
        case .sunset: return "Sunset"
        case .ice: return "Ice"
        case .wallpaper: return "Match wallpaper"
        }
    }
}

enum Layout: String, CaseIterable {
    case ringAndHalo, ring, halo

    var title: String {
        switch self {
        case .ringAndHalo: return "Ring and notch halo"
        case .ring: return "Ring only"
        case .halo: return "Notch halo only"
        }
    }
    var showsRing: Bool { self != .halo }
    var showsHalo: Bool { self != .ring }
}

enum Speed: String, CaseIterable {
    case calm, normal, fast

    var title: String {
        switch self {
        case .calm: return "Calm"
        case .normal: return "Normal"
        case .fast: return "Fast"
        }
    }
    /// Seconds for the comet to go once around the screen.
    var lapSeconds: Double {
        switch self {
        case .calm: return 12
        case .normal: return 8
        case .fast: return 5
        }
    }
}

/// Stored in ~/Library/Preferences/com.edgeglow.app.plist (`defaults read com.edgeglow.app`).
enum Prefs {
    private static let store = UserDefaults(suiteName: "com.edgeglow.app")!

    static var isOn: Bool {
        get { store.object(forKey: "on") as? Bool ?? true }
        set { store.set(newValue, forKey: "on") }
    }
    /// On: a still ring at steadyBrightness, with no breathing and no comet. Off by default.
    static var alwaysGlow: Bool {
        get { store.bool(forKey: "alwaysGlow") }
        set { store.set(newValue, forKey: "alwaysGlow") }
    }
    static var theme: ThemeChoice {
        get { ThemeChoice(rawValue: store.string(forKey: "theme") ?? "") ?? .neon }
        set { store.set(newValue.rawValue, forKey: "theme") }
    }
    static var layout: Layout {
        get { Layout(rawValue: store.string(forKey: "layout") ?? "") ?? .ringAndHalo }
        set { store.set(newValue.rawValue, forKey: "layout") }
    }
    static var speed: Speed {
        get { Speed(rawValue: store.string(forKey: "speed") ?? "") ?? .normal }
        set { store.set(newValue.rawValue, forKey: "speed") }
    }
}
