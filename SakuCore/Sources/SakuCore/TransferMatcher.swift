import Foundation

/// Gambaran ringkas sebuah transaksi untuk keperluan pencocokan.
public struct TransactionSnapshot: Sendable, Equatable {
    public var id: UUID
    public var accountID: UUID
    public var amount: Int64
    public var direction: Direction
    public var date: Date
    public var isTransfer: Bool
    /// Hanya transaksi dengan mata uang sama yang bisa dipasangkan.
    public var currencyCode: String

    public init(id: UUID, accountID: UUID, amount: Int64, direction: Direction, date: Date, isTransfer: Bool,
                currencyCode: String = "IDR") {
        self.currencyCode = currencyCode
        self.id = id
        self.accountID = accountID
        self.amount = amount
        self.direction = direction
        self.date = date
        self.isTransfer = isTransfer
    }
}

/// Mendeteksi pasangan notifikasi yang sebenarnya satu transfer internal,
/// misalnya top up GoPay dari BCA: "BCA -Rp101.000" + "GoPay +Rp100.000".
/// Tanpa ini, uang yang sama tercatat seolah dibelanjakan.
public enum TransferMatcher {

    public static func match(
        for new: TransactionSnapshot,
        among candidates: [TransactionSnapshot],
        window: TimeInterval = 15 * 60,
        maxFee: Int64 = 2_500
    ) -> TransactionSnapshot? {
        candidates
            .filter { c in
                guard c.id != new.id, c.accountID != new.accountID, !c.isTransfer,
                      c.currencyCode == new.currencyCode,
                      c.direction != new.direction,
                      abs(c.date.timeIntervalSince(new.date)) <= window
                else { return false }
                let outflow = new.direction == .expense ? new.amount : c.amount
                let inflow = new.direction == .income ? new.amount : c.amount
                let fee = outflow - inflow
                return fee >= 0 && fee <= maxFee
            }
            .min { a, b in
                let da = abs(a.date.timeIntervalSince(new.date))
                let db = abs(b.date.timeIntervalSince(new.date))
                if da != db { return da < db }
                return abs(a.amount - new.amount) < abs(b.amount - new.amount)
            }
    }
}
