import AppKit
import ClipboardEngine
import KeyboardShortcuts
@testable import Magpie

@main
enum AppLifecycleFixture {
    @MainActor
    static func main() throws {
        let home = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: false)
        guard support.resolvingSymlinksInPath().path.hasPrefix(home.path + "/"),
              Bundle.main.bundleIdentifier?.hasPrefix("com.goodfeels.magpie.lifecycle.") == true,
              !UserDefaults.standard.bool(forKey: "SUEnableAutomaticChecks") else {
            print("BLOCKED: expected isolated test home, bundle and disabled downloads")
            exit(2)
        }
        UserDefaults.standard.register(defaults: [
            "hasCompletedOnboarding": true, "launchAtLoginDesired": false, "hasWarnedHiddenStatusItem": true,
            UpdateNotice.lastLaunchedVersionKey: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")!,
        ])
        try verifyShortcutMigration()
        let db = try DatabaseManager(directoryURL: home.appendingPathComponent("history"))
        let board = NSPasteboard.withUniqueName()
        let state = AppState(database: .success(db), pasteboard: board)
        let app = NSApplication.shared
        for text in ["Synthetic first", "Synthetic second"] {
            var clip = ClipItem(contentText: text)
            try state.repository?.insert(&clip)
        }
        let receiver = Process()
        receiver.executableURL = home.appendingPathComponent("PasteReceiver")
        let receipt = home.appendingPathComponent("paste-received")
        receiver.arguments = [board.name.rawValue, receipt.path]
        // No simulated key may ever paste into the user's active application.
        let delegate = AppDelegate(appState: state) {
            guard receiver.isRunning, let app = DirectPaste.destination(),
                  app.processIdentifier == receiver.processIdentifier else { return nil }
            return app
        }
        app.delegate = delegate
        let log = support.appendingPathComponent("Magpie/lifecycle.log")
        Task { @MainActor in
            let status: Int32
            do {
                try await verify(delegate, log: log, board: board, receiver: receiver, receipt: receipt)
                status = EXIT_SUCCESS
            } catch {
                print("FAIL \(error)")
                status = EXIT_FAILURE
            }
            if receiver.isRunning { receiver.terminate() }
            state.stopMonitoring()
            board.releaseGlobally()
            try? db.dbPool.close()
            exit(status)
        }
        app.run()
        exit(EXIT_FAILURE)
    }

    struct Failure: Error { let reason: String }

    @MainActor
    static func verifyShortcutMigration() throws {
        let name = KeyboardShortcuts.Name.toggleClipboardHistory
        let defaults = UserDefaults.standard
        let marker = "didMigrateHistoryShortcutToControlCommandV"
        let old = KeyboardShortcuts.Shortcut.previousLayoutDefault
        let custom = KeyboardShortcuts.Shortcut(.j, modifiers: [.option, .command])
        guard name.shortcut == .layoutAwareDefault, name.shortcut?.modifiers == [.control, .command] else {
            throw Failure(reason: "MAG-013 incorrect fresh shortcut")
        }
        defaults.set(true, forKey: "didMigrateShortcutToKeyboardLayout")
        for value in [custom, nil, old] {
            defaults.removeObject(forKey: marker)
            name.shortcut = value
            ShortcutLayoutRules.migrateHistoryShortcutIfNeeded()
            guard name.shortcut == (value == old ? .layoutAwareDefault : value) else {
                throw Failure(reason: "MAG-013 did not respect the stored shortcut")
            }
        }
        name.shortcut = old
        ShortcutLayoutRules.migrateHistoryShortcutIfNeeded()
        guard name.shortcut == old else {
            throw Failure(reason: "MAG-013 overwrote an explicit choice after migration")
        }
        // Leave the old shortcut for the real launch path to migrate.
        defaults.removeObject(forKey: marker)
    }

    @MainActor
    static func verify(_ delegate: AppDelegate, log: URL, board: NSPasteboard,
                       receiver: Process, receipt: URL) async throws {
        let updater = delegate.softwareUpdater
        let deadline = ContinuousClock.now + .seconds(5)
        while !updater.canCheckForUpdates && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        guard updater.canCheckForUpdates, !updater.automaticallyChecksForUpdates else {
            throw Failure(reason: "MAG-011 Sparkle must start before Settings and respect opt-out")
        }
        print("PASS MAG-011 Sparkle ready at GUI launch with automatic checks disabled")
        guard KeyboardShortcuts.Name.toggleClipboardHistory.shortcut == .layoutAwareDefault,
              KeyboardShortcuts.isRegisteredInFixture(.layoutAwareDefault),
              !KeyboardShortcuts.isRegisteredInFixture(.previousLayoutDefault) else {
            throw Failure(reason: "MAG-013 launch did not migrate the previous default")
        }
        print("PASS MAG-013 new, upgraded, cleared and customized shortcuts")

        func events(_ fragment: String) throws -> Int {
            try String(contentsOf: log, encoding: .utf8).components(separatedBy: fragment).count - 1
        }
        for phase in ["launch", "wake", "screen_change"] {
            if phase != "launch" {
                let marker = "system_transition reason=" + phase
                let before = try events(marker)
                if phase == "wake" {
                    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
                } else {
                    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
                }
                let timeout = ContinuousClock.now + .seconds(2)
                while try events(marker) == before {
                    guard ContinuousClock.now < timeout else { throw Failure(reason: "MAG-010 missed " + phase) }
                    try await Task.sleep(for: .milliseconds(25))
                }
            }
            let marker = "popover_toggle_received trigger=global_shortcut"
            let before = try events(marker)
            KeyboardShortcuts.simulateKeyUp(for: .toggleClipboardHistory)
            guard try events(marker) == before + 1 else {
                throw Failure(reason: "MAG-010 expected one toggle after " + phase)
            }
            print("PASS MAG-010 one toggle after \(phase)")
            // AppKit may still be animating the previous close at the next toggle.
            let settled = ContinuousClock.now + .seconds(3)
            let shouldShow = phase != "wake"
            while (delegate.historyWindow?.isVisible == true) != shouldShow ||
                    (delegate.appState.selectedHistoryID != nil) != shouldShow {
                guard ContinuousClock.now < settled else {
                    throw Failure(reason: "MAG-010 unexpected popover state after " + phase)
                }
                try await Task.sleep(for: .milliseconds(35))
            }
            try await Task.sleep(for: .milliseconds(450))
        }
        let state = delegate.appState
        func key(_ code: UInt16, flags: NSEvent.ModifierFlags = []) throws {
            guard let window = delegate.historyWindow, window.isVisible,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                       timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "",
                       charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            else { throw Failure(reason: "MAG-017 missing test popover") }
            NSApp.sendEvent(event)
        }
        guard state.selectedHistoryID == 2 else { throw Failure(reason: "MAG-017 initial selection \(String(describing: state.selectedHistoryID))") }
        try key(125, flags: [.numericPad, .function])
        guard state.selectedHistoryID == 1 else { throw Failure(reason: "MAG-017 arrow did not move") }
        state.editingPin = state.historyEntries.last
        try key(53)
        guard state.editingPin == nil, delegate.historyWindow?.isVisible == true else {
            throw Failure(reason: "MAG-017 Escape must cancel editing without closing history")
        }
        try key(36, flags: .command)
        guard board.string(forType: .string) == "Synthetic first" else { throw Failure(reason: "MAG-017 copy") }
        try key(53)
        let closing = ContinuousClock.now + .seconds(2)
        while state.selectedHistoryID != nil || delegate.historyWindow?.isVisible == true {
            guard ContinuousClock.now < closing else { throw Failure(reason: "MAG-017 Escape") }
            try await Task.sleep(for: .milliseconds(30))
        }
        print("PASS MAG-017 local arrow, Command–Return and Escape in the real popover")
        if DirectPaste.isAvailable {
            try receiver.run()
            let end = ContinuousClock.now + .seconds(3)
            while DirectPaste.destination()?.processIdentifier != receiver.processIdentifier {
                if ContinuousClock.now > end { throw Failure(reason: "MAG-018 receiver not active") }
                try await Task.sleep(for: .milliseconds(30))
            }
            guard let destination = NSRunningApplication(processIdentifier: receiver.processIdentifier)
            else { throw Failure(reason: "MAG-018 missing receiver") }
            await DirectPaste.deliver(to: destination) { false }
            try await Task.sleep(for: .milliseconds(100))
            guard !FileManager.default.fileExists(atPath: receipt.path) else {
                throw Failure(reason: "MAG-018 delivered stale paste")
            }
            KeyboardShortcuts.simulateKeyUp(for: .toggleClipboardHistory)
            try await Task.sleep(for: .milliseconds(450))
            guard state.canPaste, state.selectedHistoryID == 2 else { throw Failure(reason: "MAG-018 target") }
            try key(36)
            let delivered = ContinuousClock.now + .seconds(3)
            while !FileManager.default.fileExists(atPath: receipt.path) {
                if ContinuousClock.now > delivered { throw Failure(reason: "MAG-018 no paste delivery") }
                try await Task.sleep(for: .milliseconds(30))
            }
            guard try String(contentsOf: receipt, encoding: .utf8) == "received" else {
                throw Failure(reason: "MAG-018 wrong clipboard generation")
            }
            print("PASS MAG-018 paste reached only the synthetic receiver")
        } else {
            print("BLOCKED MAG-018 event permission unavailable for the disposable fixture")
        }
        delegate.openSettings()
        try await Task.sleep(for: .milliseconds(350))
        guard NSApp.windows.contains(where: { $0.title == "Magpie Settings" && $0.isVisible }),
              delegate.softwareUpdater === updater, updater.canCheckForUpdates,
              !updater.automaticallyChecksForUpdates else {
            throw Failure(reason: "MAG-011 opening Settings must preserve the running updater and opt-out")
        }
        print("PASS MAG-011 Settings opened with updater still ready and automatic checks disabled")
        if CommandLine.arguments.contains("--check-public-title") {
            let address = "https://good-feels.github.io/magpie/guide.html"
            var clip = ClipItem(contentText: address)
            try state.repository?.insert(&clip)
            guard let entry = try state.repository?.searchHistoryPreviews(query: address, offset: 0, limit: 1).first
            else { throw Failure(reason: "MAG-019 missing link") }
            state.fetchTitle(for: entry)
            let timeout = ContinuousClock.now + .seconds(10)
            while state.fetchingTitleID != nil, ContinuousClock.now < timeout {
                try await Task.sleep(for: .milliseconds(40))
            }
            let hit = try state.repository?.searchHistoryPreviews(query: "How to use Magpie", offset: 0, limit: 1).first
            guard hit?.id == entry.id, try state.repository?.fetch(id: entry.id)?.contentText == address else {
                throw Failure(reason: "MAG-019 missing searchable title or changed URL")
            }
            print("PASS MAG-019 fetched and searched the public guide title, preserving the URL")
        }
    }
}
