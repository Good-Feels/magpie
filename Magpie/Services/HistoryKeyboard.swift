import AppKit
import Carbon.HIToolbox

enum HistoryKey: Equatable {
    case move(Int), confirm(copyOnly: Bool), cancel

    init?(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch Int(event.keyCode) {
        case kVK_UpArrow where flags.isEmpty: self = .move(-1)
        case kVK_DownArrow where flags.isEmpty: self = .move(1)
        case kVK_Escape where flags.isEmpty: self = .cancel
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard flags.isEmpty || flags == .command else { return nil }
            self = .confirm(copyOnly: flags == .command)
        default: return nil
        }
    }
}

@MainActor
enum DirectPaste {
    static var isAvailable: Bool { CGPreflightPostEventAccess() }

    static func destination() -> NSRunningApplication? {
        guard isAvailable, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return app
    }

    /// Only ever address the original process. Losing focus or a new copy cancels delivery.
    static func deliver(to target: NSRunningApplication, unchanged: () -> Bool) async {
        guard !target.isTerminated, unchanged(), isAvailable else { return }
        if NSWorkspace.shared.frontmostApplication == .current {
            guard target.activate(options: []) else { return }
        }
        for _ in 0..<15 {
            guard !Task.isCancelled, !target.isTerminated, unchanged() else { return }
            let active = NSWorkspace.shared.frontmostApplication
            if active == target {
                guard isAvailable, let events = pasteEvents(), unchanged(),
                      NSWorkspace.shared.frontmostApplication == target else { return }
                for event in events { event.postToPid(target.processIdentifier) }
                return
            }
            guard active == .current || active == nil else { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    static func pasteEvents() -> [CGEvent]? {
        let key = CGKeyCode(KeyboardLayoutResolver.keyCode(forCharacter: "v") ?? kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false) else { return nil }
        down.flags = .maskCommand
        up.flags = .maskCommand
        return [down, up]
    }
}
