import AppKit

/// The sparkles icon in the menu bar and its menu. The icon takes the status color while an
/// agent is busy.
final class MenuBar: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let controller: GlowController

    init(controller: GlowController) {
        self.controller = controller
        super.init()
        let icon = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Edge Glow")
        icon?.isTemplate = true
        item.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        controller.onStateChange = { [weak self] state in self?.item.button?.contentTintColor = state.color }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let title = NSMenuItem(title: "Edge Glow", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(entry("Glow on", #selector(toggle), checked: Prefs.isOn))
        menu.addItem(entry("Always glow", #selector(toggleAlwaysGlow), checked: Prefs.alwaysGlow))
        menu.addItem(.separator())
        menu.addItem(submenu("Theme", ThemeChoice.allCases.map { ($0.title, $0.rawValue, $0 == Prefs.theme) },
                             #selector(pickTheme)))
        menu.addItem(submenu("Layout", Layout.allCases.map { ($0.title, $0.rawValue, $0 == Prefs.layout) },
                             #selector(pickLayout)))
        menu.addItem(submenu("Speed", Speed.allCases.map { ($0.title, $0.rawValue, $0 == Prefs.speed) },
                             #selector(pickSpeed)))
        menu.addItem(.separator())
        menu.addItem(entry("Replay welcome", #selector(replay)))
        menu.addItem(submenu("Preview status",
                             AgentState.allCases.map { ($0.title, $0.rawValue, $0 == controller.state) },
                             #selector(preview)))
        menu.addItem(.separator())
        menu.addItem(entry("Quit Edge Glow", #selector(quit)))
    }

    private func entry(_ title: String, _ action: Selector, checked: Bool = false, value: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        item.representedObject = value
        return item
    }

    private func submenu(_ title: String, _ choices: [(String, String, Bool)], _ action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu()
        for (choiceTitle, value, checked) in choices {
            menu.addItem(entry(choiceTitle, action, checked: checked, value: value))
        }
        parent.submenu = menu
        return parent
    }

    @objc private func toggle() {
        Prefs.isOn.toggle()
        controller.rebuild()
    }

    @objc private func toggleAlwaysGlow() {
        Prefs.alwaysGlow.toggle()
        controller.rebuild()
    }

    @objc private func pickTheme(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let choice = ThemeChoice(rawValue: value) else { return }
        Prefs.theme = choice
        controller.rebuild()
    }

    @objc private func pickLayout(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let choice = Layout(rawValue: value) else { return }
        Prefs.layout = choice
        controller.rebuild()
    }

    @objc private func pickSpeed(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let choice = Speed(rawValue: value) else { return }
        Prefs.speed = choice
        controller.rebuild()
    }

    @objc private func replay() {
        controller.rebuild()
    }

    @objc private func preview(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let state = AgentState(rawValue: value) else { return }
        controller.show(state)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
