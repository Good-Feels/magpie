import Foundation

// Compiled in place of the Carbon backend in the fixture's copy of KeyboardShortcuts.
// The library's registration, handler storage and key-up dispatch run unchanged.
extension Bundle {
    static var module: Bundle { .main }
}

enum CarbonKeyboardShortcuts {
    typealias Shortcut = KeyboardShortcuts.Shortcut
    static let system: [Shortcut] = []
    static var releases: [Shortcut: (Shortcut) -> Void] = [:]
    static func register(
        _ shortcut: Shortcut, onKeyDown: @escaping (Shortcut) -> Void, onKeyUp: @escaping (Shortcut) -> Void
    ) {
        releases[shortcut] = onKeyUp
    }
    static func unregister(_ shortcut: Shortcut) { releases[shortcut] = nil }
    static func unregisterAll() { releases.removeAll() }
    static func updateEventHandler() {}
}

extension KeyboardShortcuts {
    public static func isRegisteredInFixture(_ shortcut: Shortcut) -> Bool {
        CarbonKeyboardShortcuts.releases[shortcut] != nil
    }

    public static func simulateKeyUp(for name: Name) {
        if let shortcut = getShortcut(for: name) {
            CarbonKeyboardShortcuts.releases[shortcut]?(shortcut)
        }
    }
}
