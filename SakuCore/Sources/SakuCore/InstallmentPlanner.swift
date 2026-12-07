import Foundation

public struct PlannedInstallment: Sendable, Equatable {
    public var index: Int      // mulai dari 1
    public var dueDate: Date
    public var amount: Int64
}

/// Menyusun jadwal cicilan PayLater / kartu kredit.
public enum InstallmentPlanner {

    /// Bunga flat per bulan (umum di PayLater). Sisa pembulatan masuk ke cicilan terakhir.
    public static func plan(
        principal: Int64,
        months: Int,
        monthlyInterestPercent: Double,
        firstDueDate: Date,
        calendar: Calendar = .current
    ) -> [PlannedInstallment] {
        guard principal > 0, months > 0 else { return [] }
        let interest = Int64((Double(principal) * monthlyInterestPercent / 100 * Double(months)).rounded())
        let total = principal + interest
        let base = total / Int64(months)
        let remainder = total - base * Int64(months)

        return (0..<months).map { i in
            PlannedInstallment(
                index: i + 1,
                dueDate: calendar.date(byAdding: .month, value: i, to: firstDueDate) ?? firstDueDate,
                amount: base + (i == months - 1 ? remainder : 0)
            )
        }
    }

    /// Jatuh tempo pertama: tanggal `dueDay` di bulan berikutnya setelah pembelian
    /// (disesuaikan jika bulan itu lebih pendek, misal 31 → 28 Feb).
    public static func firstDueDate(afterPurchase date: Date, dueDay: Int, calendar: Calendar = .current) -> Date {
        let startOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth) ?? date
        let daysInMonth = calendar.range(of: .day, in: .month, for: nextMonth)?.count ?? 28
        let day = min(max(dueDay, 1), daysInMonth)
        return calendar.date(byAdding: .day, value: day - 1, to: nextMonth) ?? nextMonth
    }
}
