import Foundation
import SwiftData
import SakuCore

/// Operasi uang yang menyentuh lebih dari satu akun: transfer, cicilan, pelunasan.
@MainActor
struct PaymentService {
    let context: ModelContext

    /// Transfer antar akun dicatat sebagai dua entri dengan transferGroupID yang sama.
    @discardableResult
    func transfer(amount: Int64, from: Account, to: Account, fee: Int64 = 0,
                  date: Date = .now, note: String? = nil) -> UUID {
        let group = UUID()
        let category: SakuCore.Category = to.isLiability ? .debtPayment : .transfer
        let out = LedgerEntry(amount: amount + fee, direction: .expense, category: category,
                              merchant: to.name, note: note, date: date, account: from)
        let into = LedgerEntry(amount: amount, direction: .income, category: category,
                               merchant: from.name, note: note, date: date, account: to)
        out.transferGroupID = group
        into.transferGroupID = group
        context.insert(out)
        context.insert(into)
        try? context.save()
        return group
    }

    /// Tukar valas antar akun beda mata uang, mis. BCA (IDR) → BCA Valas (USD).
    /// `paid` dalam mata uang `from`, `received` dalam mata uang `to` (satuan terkecil).
    /// Kurs tersirat disimpan sebagai kurs terbaru mata uang asing tsb.
    @discardableResult
    func exchange(paid: Int64, from: Account, received: Int64, to: Account,
                  date: Date = .now, note: String? = nil) -> UUID {
        let group = UUID()
        let out = LedgerEntry(amount: paid, direction: .expense, category: .exchange,
                              merchant: "Tukar ke \(to.currencyCode)", note: note, date: date, account: from)
        let into = LedgerEntry(amount: received, direction: .income, category: .exchange,
                               merchant: "Tukar dari \(from.currencyCode)", note: note, date: date, account: to)
        out.transferGroupID = group
        into.transferGroupID = group
        context.insert(out)
        context.insert(into)
        Self.learnRate(rupiahSide: (from, paid), foreignSide: (to, received), date: date, context: context)
        Self.learnRate(rupiahSide: (to, received), foreignSide: (from, paid), date: date, context: context)
        try? context.save()
        return group
    }

    static func learnRate(rupiahSide: (Account, Int64), foreignSide: (Account, Int64), date: Date,
                          context: ModelContext) {
        guard !rupiahSide.0.isForeign, foreignSide.0.isForeign,
              let rate = FX.impliedRate(rupiah: rupiahSide.1, foreignMinor: foreignSide.1, foreignSide.0.currency)
        else { return }
        ExchangeRate.set(foreignSide.0.currencyCode, rate, source: "exchange", at: date, in: context)
    }

    /// Membuat jadwal cicilan untuk pembelian PayLater dan memasang pengingatnya.
    @discardableResult
    func createPlan(title: String, principal: Int64, months: Int, monthlyInterestPercent: Double,
                    firstDueDate: Date, account: Account) -> [Installment] {
        let planID = UUID()
        let plan = InstallmentPlanner.plan(principal: principal, months: months,
                                           monthlyInterestPercent: monthlyInterestPercent,
                                           firstDueDate: firstDueDate)
        let installments = plan.map {
            Installment(title: title, amount: $0.amount, dueDate: $0.dueDate,
                        planID: planID, index: $0.index, count: plan.count, account: account)
        }
        installments.forEach(context.insert)

        // Bunga menambah utang di luar harga barang.
        let interest = plan.map(\.amount).reduce(0, +) - principal
        if interest > 0 {
            context.insert(LedgerEntry(amount: interest, direction: .expense, category: .bills,
                                       merchant: "Bunga \(title)", account: account))
        }
        try? context.save()
        installments.forEach { BillReminders.schedule($0) }
        return installments
    }

    /// Menandai cicilan lunas. Jika `source` diisi, sekalian mencatat transfer
    /// dari akun itu ke akun PayLater (utang berkurang, saldo sumber berkurang).
    func markPaid(_ installment: Installment, from source: Account?, date: Date = .now) {
        if let source, let liability = installment.account {
            transfer(amount: installment.amount, from: source, to: liability, date: date,
                     note: installment.label)
        }
        installment.isPaid = true
        installment.paidAt = date
        try? context.save()
        BillReminders.cancel(installment)
    }

    /// Dipakai CaptureService: notifikasi pembayaran sudah tercatat sebagai `existingEntry`,
    /// tinggal tambah sisi masuk di akun PayLater dan tandai lunas.
    func recordPayment(of installment: Installment, existingEntry: LedgerEntry) {
        guard let liability = installment.account else { return }
        let group = UUID()
        existingEntry.transferGroupID = group
        existingEntry.category = .debtPayment
        let into = LedgerEntry(amount: installment.amount, direction: .income, category: .debtPayment,
                               merchant: existingEntry.account?.name, note: installment.label,
                               date: existingEntry.date, account: liability)
        into.transferGroupID = group
        context.insert(into)
        installment.isPaid = true
        installment.paidAt = existingEntry.date
        BillReminders.cancel(installment)
    }

    /// Menghapus entri; jika bagian dari transfer, pasangannya ikut dihapus.
    func delete(_ entry: LedgerEntry) {
        if let group = entry.transferGroupID {
            let all = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
            all.filter { $0.transferGroupID == group }.forEach(context.delete)
        } else {
            context.delete(entry)
        }
        try? context.save()
    }
}
