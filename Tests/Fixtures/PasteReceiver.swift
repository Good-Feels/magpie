// Synthetic paste destination. Only inspect the named test pasteboard.
import AppKit

let app = NSApplication.shared
let board = NSPasteboard(name: .init(CommandLine.arguments[1]))
guard board.name != NSPasteboard.general.name else { exit(2) }
let receipt = URL(fileURLWithPath: CommandLine.arguments[2])
let window = NSWindow(contentRect: NSRect(x: 260, y: 250, width: 300, height: 75),
                      styleMask: [.titled], backing: .buffered, defer: false)
window.title = "Magpie paste test"
app.setActivationPolicy(.accessory)
let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
    if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
       event.charactersIgnoringModifiers?.lowercased() == "v" {
        let result = board.string(forType: .string) == "Synthetic second" ? "received" : "incorrect"
        try? Data(result.utf8).write(to: receipt, options: .atomic)
        return nil
    }
    return event
}
DispatchQueue.main.async {
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 12) { exit(1) }
app.run()
