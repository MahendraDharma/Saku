#if DEBUG
import Foundation
import SwiftData
import SakuCore

/// Data contoh untuk mencoba tampilan di simulator. Jalankan dengan argumen peluncuran `-demo`
/// (menghapus data lama lalu mengisi ulang). Hanya ada di build Debug.
enum DemoData {
    @MainActor
    static func seedIfRequested(_ context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains("-demo") else { return }
        try? context.delete(model: LedgerEntry.self)
        try? context.delete(model: Installment.self)
        try? context.delete(model: PendingCapture.self)
        try? context.delete(model: ExchangeRate.self)
        try? context.delete(model: Account.self)

        let bca = Account(name: "Tabungan Utama", provider: .bca, openingBalance: 30_000_000, sortOrder: 0)
        let blu = Account(name: "Harian", provider: .blu, openingBalance: 450_000, sortOrder: 1)
        let gopay = Account(name: "GoPay", provider: .gopay, openingBalance: 250_000, sortOrder: 2)
        let usd = Account(name: "BCA USD", provider: .bca, openingBalance: 5_000, sortOrder: 3)
        usd.currencyCode = "USD"
        let sgd = Account(name: "blu SGD", provider: .blu, openingBalance: 6_730, sortOrder: 4)
        sgd.currencyCode = "SGD"
        let later = Account(name: "GoPay Later", provider: .gopayLater, creditLimit: 5_000_000, dueDay: 5, sortOrder: 5)
        [bca, blu, gopay, usd, sgd, later].forEach(context.insert)

        let cal = Calendar.current
        func day(_ d: Int) -> Date { cal.date(byAdding: .day, value: -d, to: .now) ?? .now }
        let add: (Int64, Direction, SakuCore.Category, String, Date, Account) -> Void = { a, dir, cat, m, d, acc in
            context.insert(LedgerEntry(amount: a, direction: dir, category: cat, merchant: m, date: d,
                                       source: .notification, account: acc))
        }
        add(18_000, .expense, .food, "Kopi Kenangan", day(0), gopay)
        add(52_500, .expense, .groceries, "Indomaret", day(1), blu)
        add(12_000, .expense, .transport, "GoRide", day(1), gopay)
        add(8_500_000, .income, .income, "Gaji", day(6), bca)
        add(2_500, .expense, .shopping, "Steam", day(3), usd) // USD 25,00

        let pay = PaymentService(context: context)
        pay.exchange(paid: 1_580_000, from: bca, received: 10_000, to: usd, date: day(2)) // USD 100 @ 15.800
        ExchangeRate.set("SGD", 12_158, source: "manual", at: day(6), in: context)
        let jaket = LedgerEntry(amount: 600_000, direction: .expense, category: .shopping,
                                merchant: "Tokopedia · Jaket", date: day(4), account: later)
        context.insert(jaket)
        pay.createPlan(title: "Tokopedia · Jaket", principal: 600_000, months: 3, monthlyInterestPercent: 2.5,
                       firstDueDate: InstallmentPlanner.firstDueDate(afterPurchase: day(4), dueDay: 5), account: later,
                       purchaseDate: day(4), purchase: jaket)
        // Contoh riwayat automation: BCA baru saja jalan, GoPay sudah lama.
        AutomationMonitor.clear()
        var log = AutomationLog()
        log.append(AutomationRun(provider: .gopay, date: cal.date(byAdding: .day, value: -9, to: .now) ?? .now,
                                 result: .ignored, summary: "Notifikasi promo."))
        log.append(AutomationRun(provider: .bca, date: cal.date(byAdding: .minute, value: -3, to: .now) ?? .now,
                                 result: .recorded, summary: "Keluar Rp200.360 · Transfer keluar"))
        UserDefaults.standard.set(log.encoded(), forKey: AutomationMonitor.key)
        // Dua contoh "Perlu Dicek" (layar Figma 05).
        let review = PendingCapture(provider: .bca, title: "Transaksi Kartu Debit",
                                    body: "Transaksi Rp150.000 di SPBU 34.123 telah diproses.",
                                    receivedAt: cal.date(byAdding: .minute, value: -45, to: .now) ?? .now,
                                    reason: "Belum yakin ini uang masuk atau keluar.", fingerprint: "demo-1")
        review.parsedAmount = 150_000
        let noAccount = PendingCapture(provider: .ovo, title: "Pembayaran Berhasil",
                                       body: "Pembayaran Rp45.000 ke Warung Bu Sri berhasil.", receivedAt: day(1),
                                       reason: "Belum ada akun OVO. Tambahkan akunnya, lalu coba lagi.",
                                       fingerprint: "demo-2")
        [review, noAccount].forEach(context.insert)
        // `-cardArt <folder>` berisi bca.png / blu.png → dipasang sebagai gambar kartu (cek tampilan saja).
        if let dir = UserDefaults.standard.string(forKey: "cardArt") {
            for (file, account) in [("bca.png", bca), ("blu.png", blu)] {
                if let raw = FileManager.default.contents(atPath: dir + "/" + file) {
                    account.cardImageData = CardArt.prepare(raw)
                }
            }
        }
        try? context.save()
    }

    /// `-screen bank|valas|paylater|review|guide|bills|add|add-paylater` membuka layar itu langsung (untuk cek tampilan di simulator).
    static var requestedScreen: String? { UserDefaults.standard.string(forKey: "screen") }
}
#endif
