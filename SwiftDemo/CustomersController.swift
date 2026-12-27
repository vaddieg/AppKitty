import AppKit
import AppKitty

// ─────────────────────────────────────────────────────────────────────────────
// CONTROLLER (screen) — customers. Same pattern, simpler: the table is a
// static list fed from the model; no search, no mutations.
// ─────────────────────────────────────────────────────────────────────────────

final class CustomersController: NSViewController, NSTableViewDataSource {
    @objc dynamic var customerTable: NSTableView!

    var store: InvoiceStore = .shared

    override func viewDidLoad() {
        super.viewDidLoad()
        customerTable?.appearance = NSAppearance(named: .aqua)
    }

    // Convenience-only: keeps every designated init of NSViewController
    // inherited (the ObjC category reaches init(nibName:bundle:) via
    // [self init]), and chains to the category's html init to parse.
    convenience init?(html: String, store: InvoiceStore) {
        self.init(html: html)
        self.store = store
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        store.customers.count
    }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        guard row >= 0, row < store.customers.count else { return "" }
        let c = store.customers[row]
        switch tableColumn?.identifier.rawValue {
        case "Name":     return c.name
        case "City":     return c.city
        case "Invoices": return "\(c.invoices)"
        default:         return ""
        }
    }
}
