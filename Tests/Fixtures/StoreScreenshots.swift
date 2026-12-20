import AppKit
import ClipboardEngine
import SwiftUI
@testable import Magpie

/// Render only the production history view, never a screen or a real clipboard.
@main @MainActor
enum StoreScreenshots {
    static func main() async throws {
        let app = NSApplication.shared
        let home = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: false)
        precondition(support.resolvingSymlinksInPath().path.hasPrefix(home.path + "/"))
        precondition(Bundle.main.bundleIdentifier?.hasPrefix("com.goodfeels.magpie.screens.") == true)
        UserDefaults.standard.set(false, forKey: "analyticsEnabled")
        let db = try DatabaseManager(directoryURL: home.appendingPathComponent("history"))
        let board = NSPasteboard.withUniqueName()
        let state = AppState(database: .success(db), pasteboard: board)
        defer { state.closeHistory(); board.releaseGlobally(); try? db.dbPool.close() }
        guard state.accessChecker.hasAccess, let repo = state.repository else {
            print("BLOCKED: clipboard permission indicator or database unavailable")
            exit(2)
        }
        let now = Date()
        let data: [(String, String?, String?, String, String)] = [
            ("24 Birch Street, Suite 5", "Studio address", nil, "Notes", "com.apple.Notes"),
            ("Thanks for stopping by the studio!", "Thank you", nil, "Mail", "com.apple.mail"),
            ("Meet at the north entrance at noon.", nil, nil, "Messages", "com.apple.MobileSMS"),
            ("https://example.org/trails", nil, "Coastal trails near the studio", "Safari", "com.apple.Safari"),
            ("The studio opens at 9 on Saturday.", nil, nil, "Calendar", "com.apple.iCal"),
            ("https://example.org/field-guide", nil, "A field guide to shorebirds", "Safari", "com.apple.Safari"),
            ("Pick up two rolls of film on the way.", nil, nil, "Reminders", "com.apple.reminders"),
            ("Studio workshop • Saturday morning", nil, nil, "Notes", "com.apple.Notes"),
            ("https://example.org/studio", nil, "Studio workshop schedule", "Safari", "com.apple.Safari"),
            ("We can print the photos next week.", nil, nil, "Mail", "com.apple.mail")
        ]
        for (i, row) in data.enumerated() {
            var clip = ClipItem(contentText: row.0, sourceAppBundleID: row.4, sourceAppName: row.3,
                                isPinned: row.1 != nil, createdAt: now.addingTimeInterval(-Double(i + 1) * 180))
            clip.pinName = row.1
            clip.linkTitle = row.2
            try repo.insert(&clip)
        }
        let view = NSHostingController(rootView: ClipboardHistoryView().environmentObject(state)
            .background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentViewController: view)
        window.isReleasedWhenClosed = false
        window.setContentSize(.init(width: 360, height: 520))
        window.orderBack(nil)
        defer { window.close() }
        for (image, query, dark, headline, detail) in [
            ("01-history", "", false, "Find the clip\nyou copied\nearlier.", "Open your history with ⌃⌘V.\nChoose a clip to copy it again."),
            ("02-search", "studio", true, "One word.\nEvery match.", "Search copied text, page titles\nand the names you give your pins."),
            ("03-pins", "", false, "Give a favorite\na name.", "Pin an address once. Find it by\nname and paste the full address.")
        ] {
            app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.appearance = app.appearance
            state.closeHistory()
            state.searchText = query
            state.openHistory()
            let expected = query.isEmpty ? data.count : 6
            for _ in 0..<80 {
                if state.historyCount == expected { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            guard state.historyCount == expected else {
                print("FAIL: unexpected result count", state.historyCount as Any)
                exit(1)
            }
            if image == "01-history" { state.moveSelection(by: 2) }
            if image == "03-pins" { state.editingPin = state.historyEntries[0] }
            try await Task.sleep(for: .milliseconds(520))
            let live = view.view
            live.layoutSubtreeIfNeeded()
            live.displayIfNeeded()
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 720, pixelsHigh: 1040,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = live.bounds.size
            live.cacheDisplay(in: live.bounds, to: rep)
            let shot = NSImage(size: rep.size)
            shot.addRepresentation(rep)
            let png = compose(shot, headline, detail, dark: dark, mint: image == "03-pins")
            try png.write(to: output.appendingPathComponent(image + ".png"), options: .atomic)
            print("PASS", image, expected, "synthetic clips", png.count, "bytes")
        }
    }

    static func compose(_ shot: NSImage, _ headline: String, _ detail: String, dark: Bool, mint: Bool) -> Data {
        let canvas = CGContext(data: nil, width: 2560, height: 1600, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let ctx = NSGraphicsContext(cgContext: canvas, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: 2, y: 2)
        func color(_ rgb: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        let ink = color(dark ? 0xf6f7ff : 0x151d3b)
        let lower = color(dark ? 0x293873 : mint ? 0xace5db : 0xb8bdf5)
        let upper = color(dark ? 0x10152e : mint ? 0xf2faf6 : 0xf6f5ff)
        NSGradient(starting: lower, ending: upper)!.draw(in: NSRect(x: 0, y: 0, width: 1280, height: 800), angle: 138)
        let box = NSRect(x: 724, y: 75, width: 450, height: 650)
        let path = NSBezierPath(roundedRect: box, xRadius: 23, yRadius: 23)
        NSGraphicsContext.saveGraphicsState()
        let shade = NSShadow()
        shade.shadowColor = color(0x101935).withAlphaComponent(0.28)
        shade.shadowBlurRadius = 42
        shade.shadowOffset = .init(width: 0, height: -16)
        shade.set()
        color(dark ? 0x262626 : 0xf5f5f5).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        shot.draw(in: box)
        NSGraphicsContext.restoreGraphicsState()
        func line(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ tint: NSColor) {
            let a: [NSAttributedString.Key:Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                    .foregroundColor: tint, .kern: size > 55 ? -2 : 0]
            precondition((s as NSString).size(withAttributes: a).width < 616)
            (s as NSString).draw(at: NSPoint(x:x, y:y), withAttributes:a)
        }
        NSImage(contentsOfFile: "docs/assets/app-icon.png")!.draw(in: NSRect(x: 88, y: 625, width: 80, height: 80))
        line("Magpie", 182, 645, 35, .semibold, ink)
        let lines = headline.split(separator: "\n")
        for (i, s) in lines.enumerated() {
            line(String(s), 94, 475 - CGFloat(i)*88 - (lines.count == 2 ? 44 : 0), 81, .bold, ink)
        }
        for (i, s) in detail.split(separator: "\n").enumerated() {
            line(String(s), 99, 182 - CGFloat(i)*40, 30, .regular, ink.withAlphaComponent(0.85))
        }
        return NSBitmapImageRep(cgImage: canvas.makeImage()!).representation(using: .png, properties: [:])!
    }
}
