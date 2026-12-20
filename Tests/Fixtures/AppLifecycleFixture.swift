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
        let db = try DatabaseManager(directoryURL: home.appendingPathComponent("history"))
        let board = NSPasteboard.withUniqueName()
        let state = AppState(database: .success(db), pasteboard: board)
        let app = NSApplication.shared
        let delegate = AppDelegate(appState: state)
        app.delegate = delegate
        let log = support.appendingPathComponent("Magpie/lifecycle.log")
        Task { @MainActor in
            let status: Int32
            do {
                try await verify(delegate, log: log)
                status = EXIT_SUCCESS
            } catch {
                print("FAIL \(error)")
                status = EXIT_FAILURE
            }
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
    static func verify(_ delegate: AppDelegate, log: URL) async throws {
        let updater = delegate.softwareUpdater
        let deadline = ContinuousClock.now + .seconds(5)
        while !updater.canCheckForUpdates && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        guard updater.canCheckForUpdates, !updater.automaticallyChecksForUpdates else {
            throw Failure(reason: "MAG-011 Sparkle must start before Settings and respect opt-out")
        }
        print("PASS MAG-011 Sparkle ready at GUI launch with automatic checks disabled")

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
            try await Task.sleep(for: .milliseconds(350))
        }
        delegate.openSettings()
        try await Task.sleep(for: .milliseconds(350))
        guard NSApp.windows.contains(where: { $0.title == "Magpie Settings" && $0.isVisible }),
              delegate.softwareUpdater === updater, updater.canCheckForUpdates,
              !updater.automaticallyChecksForUpdates else {
            throw Failure(reason: "MAG-011 opening Settings must preserve the running updater and opt-out")
        }
        print("PASS MAG-011 Settings opened with updater still ready and automatic checks disabled")
    }
}
