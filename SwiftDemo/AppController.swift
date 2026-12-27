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

        let next: NSViewController
        if let cached = screens[screen] {
            next = cached
        } else {
            let created: NSViewController?
            switch screen {
            case "customers": created = CustomersController(html: "customers", store: .shared)
            default:          created = InvoicesController(html: "invoices", store: .shared)
            }
            guard let created else { return }
            next = created
            screens[screen] = created
            addChild(created)
        }
        let nextView = next.view
        currentScreen = screen
        injected?.removeFromSuperview()
        nextView.frame = host.bounds
        nextView.autoresizingMask = [.width, .height]
        host.addSubview(nextView)
        injected = nextView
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
        view.window?.appearance = dark ? NSAppearance(named: .darkAqua) : NSAppearance(named: .aqua)
        ak_relayout()
        show(currentScreen)
    }
}
