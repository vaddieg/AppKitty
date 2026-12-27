import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// MODEL — plain data + rules. No AppKit, no views, no AppKitty in here.
// ─────────────────────────────────────────────────────────────────────────────

struct Invoice {
    let id: Int
    let customer: String
    let amount: Double
    let status: String
}

struct Customer {
    let name: String
    let city: String
    let invoices: Int
}

/// The app's data. Controllers read/filter it; the HTML views only ever
/// see what a controller feeds them (table rows, labels).
final class InvoiceStore {
    static let shared = InvoiceStore()

    private(set) var invoices: [Invoice] = [
        Invoice(id: 1042, customer: "Ada Lovelace",  amount: 1200.00, status: "Paid"),
        Invoice(id: 1041, customer: "Grace Hopper",  amount:  840.50, status: "Open"),
        Invoice(id: 1040, customer: "Alan Turing",   amount: 2210.00, status: "Paid"),
        Invoice(id: 1039, customer: "Edsger Dijkstra", amount: 460.00, status: "Overdue"),
    ]

    private(set) var customers: [Customer] = [
        Customer(name: "Ada Lovelace",    city: "London", invoices: 12),
        Customer(name: "Grace Hopper",    city: "New York", invoices: 8),
        Customer(name: "Alan Turing",     city: "Manchester", invoices: 5),
        Customer(name: "Edsger Dijkstra", city: "Rotterdam", invoices: 3),
    ]

    /// Case-insensitive filter on customer name (or id when numeric).
    func invoices(matching query: String) -> [Invoice] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return invoices }
        let normalizedQuery = q.lowercased()
        return invoices.filter {
            $0.customer.lowercased().contains(normalizedQuery)
            || String($0.id).contains(q)
        }
    }

    /// Append a demo invoice (stands in for a real create flow).
    func addInvoice() {
        let nextId = (invoices.map(\.id).max() ?? 1000) + 1
        invoices.insert(Invoice(id: nextId, customer: "New Customer",
                                amount: Double((nextId % 7) + 1) * 100, status: "Open"), at: 0)
    }
}
