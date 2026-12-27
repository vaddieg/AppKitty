import AppKit
import AppKitty

// ─────────────────────────────────────────────────────────────────────────────
// CONTROLLER (application) — window + shell. The shell view is shell.html;
// child screen controllers are embedded into its #content host, so the
// sidebar never re-parses when switching screens.
// ─────────────────────────────────────────────────────────────────────────────

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var controller: AppController!

    /// Closing the window quits the app (no lingering process without UI).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let ctrl = AppController(html: "shell") else { NSApp.terminate(nil); return }
        controller = ctrl
        let view = controller.view

        let minSize = controller.ak_minimumContentSize()
        let size = view.frame.size
        let frame = NSRect(x: 0, y: 0,
                           width: max(minSize.width, size.width),
                           height: max(minSize.height, size.height))
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.contentMinSize = minSize
        window.title = "Acme — Swift + AppKitty"
        // The demo's default theme is light even when the system is dark.
        window.appearance = NSAppearance(named: .aqua)
        window.contentViewController = controller
        window.center()
        window.makeKeyAndOrderFront(nil)

        // Headless render hook (same trick as the ObjC demo).
        if let path = ProcessInfo.processInfo.environment["AK_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if ProcessInfo.processInfo.environment["AK_DARK"] != nil {
                    let sw = NSSwitch()
                    sw.state = .on
                    self.controller.toggleDark(sw)
                }
                if ProcessInfo.processInfo.environment["AK_TYPE"] != nil,
                   let inv = self.controller.screens["invoices"] as? InvoicesController {
                    inv.searchField?.stringValue = "ada"
                    NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: inv.searchField)
                }
                let content = self.window.contentView!
                // Force a full display pass first: layer-backed content (e.g.
                // NSTableView row cells) is not always flushed into the
                // window bitmap by cacheDisplay alone.
                func forceDisplay(_ v: NSView) {
                    v.displayIfNeeded()
                    for sub in v.subviews { forceDisplay(sub) }
                }
                forceDisplay(content)
                CATransaction.flush()
                // Capture the real on-screen window (layer-backed table rows
                // do not always survive contentView cacheDisplay).
                var img: CGImage?
                if ProcessInfo.processInfo.environment["AK_SCREENSHOT"] != nil {
                    img = CGWindowListCreateImage(.null, .optionIncludingWindow,
                                                  CGWindowID(self.window.windowNumber), [.boundsIgnoreFraming])
                }
                if img == nil {
                    let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
                    content.cacheDisplay(in: content.bounds, to: rep)
                    img = rep.cgImage
                }
                if let img = img {
                    let rep = NSBitmapImageRep(cgImage: img)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                NSApp.terminate(nil)
            }
        }
    }
}
