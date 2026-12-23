// Edge Glow: car-style ambient light around the edges of the Mac screen.
// A dim neon line breathes all the way around, a bright comet with a soft tail chases over it,
// a halo hugs the notch, and a welcome sweep runs from the notch down both sides when it starts,
// the screen wakes or the Mac is unlocked. AI agents and scripts can light it up with their
// status (see Status.swift). Choices live in the sparkles menu in the menu bar.
//
// Start and stop it with:  ./glow.sh start   ./glow.sh stop
// After changing a setting in Prefs.swift: ./glow.sh restart

import AppKit

// `edge-glow wallpaper-colors` prints the colors Match wallpaper would use, then quits.
if CommandLine.arguments.dropFirst().first == "wallpaper-colors" {
    guard let screen = NSScreen.screens.first, let colors = wallpaperColors(for: screen) else {
        print("The wallpaper could not be read or has no vivid colors; Match wallpaper uses Ice.")
        exit(0)
    }
    print(colors.map(hex).joined(separator: " "))
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // no Dock icon; the menu bar icon is the way in

guard !NSScreen.screens.isEmpty else {
    FileHandle.standardError.write("No screen found\n".data(using: .utf8)!)
    exit(1)
}

let controller = GlowController()
let menuBar = MenuBar(controller: controller)
let statusListener = StatusListener { controller.show($0) }
controller.rebuild()

// Build again (which replays the welcome sweep) when the screen wakes, when the Mac is unlocked
// (the lock screen covers a sweep played at wake), and when the screen size changes.
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                                  object: nil, queue: .main) { _ in controller.rebuild() }
DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"),
                                                    object: nil, queue: .main) { _ in controller.rebuild() }
NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                       object: nil, queue: .main) { _ in controller.rebuild() }
app.run()
