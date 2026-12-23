import AppKit
import notify

/// What an AI coding agent (Claude, Codex, Cursor) or any script says it is doing. Sent with
/// `./glow.sh notify <state>` or `notifyutil -p com.edgeglow.status.<state>`.
enum AgentState: String, CaseIterable {
    case idle, thinking, waiting, done, error

    var title: String {
        switch self {
        case .idle: return "Idle"
        case .thinking: return "Thinking"
        case .waiting: return "Waiting for you"
        case .done: return "Done"
        case .error: return "Error"
        }
    }

    /// The status color; idle has none (the theme's own colors).
    var color: NSColor? {
        switch self {
        case .idle: return nil
        case .thinking: return Theme.rgb(0.7, 0.45, 1)
        case .waiting: return Theme.rgb(1, 0.68, 0.1)
        case .done: return Theme.rgb(0.2, 1, 0.5)
        case .error: return Theme.rgb(1, 0.2, 0.25)
        }
    }

    /// How fast the comet runs: twice as fast while thinking, half while waiting for you.
    var cometSpeed: Float {
        switch self {
        case .thinking: return 2
        case .waiting: return 0.5
        default: return 1
        }
    }

    /// The signal name this state arrives on.
    var signal: String { "com.edgeglow.status.\(rawValue)" }
}

/// Listens for the status signals. These are macOS's own lightweight notifications, so a sender
/// needs nothing but `notifyutil`, and a signal with nobody listening costs nothing.
final class StatusListener {
    private var tokens: [Int32] = []

    init(onChange: @escaping (AgentState) -> Void) {
        for state in AgentState.allCases {
            var token: Int32 = 0
            notify_register_dispatch(state.signal, &token, DispatchQueue.main) { _ in onChange(state) }
            tokens.append(token)
        }
    }

    deinit { tokens.forEach { notify_cancel($0) } }
}
