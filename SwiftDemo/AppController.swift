import AppKit
import AppKitty

// ─────────────────────────────────────────────────────────────────────────────
// CONTROLLER (shell) — owns the sidebar view (shell.html) and swaps child
// screen controllers into the #content host. Each child is a full MVC stack
// of its own (its controller parsed its own HTML with itself as owner).
// ─────────────────────────────────────────────────────────────────────────────

final class AppController: NSViewController {
    /// Bound from shell.html via data-outlet="contentHost".
    @objc dynamic var contentHost: NSView!

    private var currentScreen = "invoices"
    /// The screen view currently embedded in the content host. NSBox redirects
    /// addSubview into its contentView, so clearing "all subviews" would also
    /// detach the contentView — track the injection instead.
    private var injected: NSView?

    override func viewDidLoad() {
        super.viewDidLoad()
        show(currentScreen)
    }

    private func show(_ screen: String) {
        guard let host = contentHost else { return }
        var fresh: NSViewController?
        switch screen {
        case "customers": fresh = CustomersController(html: "customers", store: .shared)
        default:          fresh = InvoicesController(html: "invoices", store: .shared)
        }
        guard let first = fresh else { return }
        let next: NSViewController
        if let cached = screens[screen] {
            next = cached
        } else {
            next = first
            screens[screen] = first
            addChild(first)
        }
        guard next.view != nil else { return }
        currentScreen = screen
        injected?.removeFromSuperview()
        next.view.frame = host.bounds
        next.view.autoresizingMask = [.width, .height]
        host.addSubview(next.view)
        injected = next.view
    }

    // One retained controller per screen: AppKit holds a table's dataSource
    // weakly, so the controller owning it must stay alive for the table to
    // render rows. Caching also preserves each screen's state across swaps.
    var screens: [String: NSViewController] = [:]

    // Sidebar actions (data-action in shell.html).
    @objc func showInvoices(_ sender: Any?) { show("invoices") }
    @objc func showCustomers(_ sender: Any?) { show("customers") }

    /// Light is the default (app.css); dark registers dark.css as an
    /// OVERRIDING registry sheet, then re-style + re-embed the current screen
    /// so the child view picks up the new palette too.
    @objc func toggleDark(_ sender: Any?) {
        let dark = (sender as? NSSwitch).map { $0.state == .on } ?? true
        if dark {
            let css = (Bundle.main.path(forResource: "dark", ofType: "css"))
                .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
            if let css, !css.isEmpty {
                AKStyleRegistry.shared().registerCSS(css, named: "dark", overridingPageCSS: true)
            }
        } else {
            AKStyleRegistry.shared().removeSheetNamed("dark")
        }
        // Native chrome (titlebar, switch, placeholder tint) follows the
        // window appearance, not our CSS palette.
        view.window?.appearance = dark ? NSAppearance(named: .darkAqua) : nil
        ak_relayout()
        show(currentScreen)
    }
}
