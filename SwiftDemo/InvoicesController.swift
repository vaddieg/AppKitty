import AppKit
import AppKitty

// ─────────────────────────────────────────────────────────────────────────────
// CONTROLLER (screen) — invoices. The view is invoices.html (markup only);
// the table rows come from the MODEL via this controller, which implements
// NSTableViewDataSource/Delegate (wired by data-datasource/data-delegate).
// ─────────────────────────────────────────────────────────────────────────────

final class InvoicesController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    /// Bound from invoices.html via data-outlet.
    @objc dynamic var searchField: NSTextField!
    @objc dynamic var invoiceTable: NSTableView!
    @objc dynamic var statusLabel: NSTextField!

    var store: InvoiceStore = .shared

    override func viewDidLoad() {
        super.viewDidLoad()
        // This screen uses a light table card in both themes.
        invoiceTable?.appearance = NSAppearance(named: .aqua)
        // NSTextField's action fires on Return, not while typing.
        searchField?.delegate = self
    }

    // Convenience-only: keeps every designated init of NSViewController
    // inherited (the ObjC category reaches init(nibName:bundle:) via
    // [self init]), and chains to the category's html init to parse.
    convenience init?(html: String, store: InvoiceStore) {
        self.init(html: html)
        self.store = store
    }

    // MARK: NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        return store.invoices(matching: searchField?.stringValue ?? "").count
    }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        let list = store.invoices(matching: searchField?.stringValue ?? "")
        guard row >= 0, row < list.count else { return "" }
        let inv = list[row]
        switch tableColumn?.identifier.rawValue {
        case "#":        return "\(inv.id)"
        case "Customer": return inv.customer
        case "Amount":   return String(format: "$%.2f", inv.amount)
        case "Status":   return inv.status
        default:         return ""
        }
    }

    // MARK: NSTableViewDelegate

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let label = statusLabel else { return }
        let row = invoiceTable?.selectedRow ?? -1
        let list = store.invoices(matching: searchField?.stringValue ?? "")
        label.stringValue = row >= 0 && row < list.count
            ? "\(list[row].customer): \(list[row].status)"
            : "Select a row…"
    }

    // MARK: Actions (data-action in invoices.html)

    @objc func addInvoice(_ sender: Any?) {
        store.addInvoice()
        invoiceTable?.reloadData()
        statusLabel?.stringValue = "Invoice added — model updated, table reloaded."
    }

    @objc func filterChanged(_ sender: Any?) {
        invoiceTable?.reloadData()
        invoiceTable?.deselectAll(nil)
        statusLabel?.stringValue = "Select a row…"
    }

    func controlTextDidChange(_ notification: Notification) {
        filterChanged(notification.object)
    }
}
