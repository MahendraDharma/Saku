import Foundation
import SwiftData
import SakuCore

enum EntrySource: String, Codable {
    case manual, notification, shortcut
}

/// Satu "kartu": rekening bank, e-wallet, PayLater, kartu kredit, atau tunai.
/// Untuk akun kewajiban (PayLater/kartu kredit) saldo negatif = utang.
@Model
final class Account {
    var id: UUID = UUID()
    var name: String = ""
    var providerRaw: String = Provider.other.rawValue
    var openingBalance: Int64 = 0
    /// Limit PayLater / kartu kredit. 0 = tidak diatur.
    var creditLimit: Int64 = 0
    /// Tanggal jatuh tempo bulanan (1–31). 0 = tidak diatur.
    var dueDay: Int = 0
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    /// Nomor rekening / VA milik akun ini (cukup 4 digit terakhir), dipisah koma.
    /// Dipakai mengenali transfer ke akun sendiri, mis. BRImo "rekening tujuan XXXX0509"
    /// atau BRIVA top up GoPay.
    var numberHints: String?
    /// Mata uang akun. "IDR" untuk semua akun biasa; rekening valas (mis. BCA/blu valas USD) pakai kode lain.
    /// Semua nominal entri akun ini dalam satuan terkecil mata uang tsb.
    var currencyCode: String = "IDR"
    /// Gambar desain kartu pilihan pengguna (JPEG, sudah dipotong ke rasio kartu 85,6×54 mm).
    /// Saku tidak membawa gambar/logo bank sendiri — pengguna yang memilih gambarnya.
    @Attribute(.externalStorage) var cardImageData: Data?

    @Relationship(deleteRule: .cascade, inverse: \LedgerEntry.account)
    var entries: [LedgerEntry]? = []

    @Relationship(deleteRule: .cascade, inverse: \Installment.account)
    var installments: [Installment]? = []

    init(name: String, provider: Provider, openingBalance: Int64 = 0,
         creditLimit: Int64 = 0, dueDay: Int = 0, sortOrder: Int = 0) {
        self.name = name
        self.providerRaw = provider.rawValue
        self.openingBalance = openingBalance
        self.creditLimit = creditLimit
        self.dueDay = dueDay
        self.sortOrder = sortOrder
    }

    var provider: Provider {
        get { Provider(rawValue: providerRaw) ?? .other }
        set { providerRaw = newValue.rawValue }
    }

    var kind: ProviderKind { provider.kind }
    var isLiability: Bool { kind.isLiability }
    var currency: Currency { Currency.find(currencyCode) }
    var isForeign: Bool { !currency.isRupiah }

    func format(_ minor: Int64, signed: Bool = false) -> String { currency.format(minor, signed: signed) }

    /// Nilai setara Rupiah; nil jika valas dan kursnya belum diatur.
    func rupiah(_ minor: Int64, rates: [String: Double]) -> Int64? {
        if !isForeign { return minor }
        guard let rate = rates[currencyCode] else { return nil }
        return FX.toRupiah(minor, currency, rate: rate)
    }

    /// True jika `number` (mis. "XXXX0509" atau "8877012345678") cocok dengan salah satu petunjuk nomor.
    func owns(number: String) -> Bool {
        let digits = number.filter(\.isNumber)
        guard digits.count >= 4 else { return false }
        return (numberHints ?? "").split(separator: ",").contains { hint in
            let h = hint.filter(\.isNumber)
            guard h.count >= 4 else { return false }
            // Nomor di notifikasi sering disamarkan ("XXXX0509"): cocok jika yang lebih pendek
            // adalah akhiran dari yang lebih panjang.
            return h.count <= digits.count ? digits.hasSuffix(h) : h.hasSuffix(digits)
        }
    }

    var balance: Int64 {
        openingBalance + (entries ?? []).reduce(0) { $0 + $1.signedAmount }
    }

    /// Utang yang belum dibayar (khusus akun kewajiban).
    var outstandingDebt: Int64 { max(0, -balance) }

    var availableLimit: Int64? {
        creditLimit > 0 ? max(0, creditLimit - outstandingDebt) : nil
    }

    func stats(for month: Date, calendar: Calendar = .current) -> MonthStats {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? month
        var stats = MonthStats()
        stats.startBalance = openingBalance
        for e in entries ?? [] {
            if e.date < start {
                stats.startBalance += e.signedAmount
            } else if e.date < end {
                if e.direction == .income { stats.moneyIn += e.amount } else { stats.used += e.amount }
                if !e.isInternalMovement {
                    if e.direction == .income { stats.realIncome += e.amount } else { stats.realSpending += e.amount }
                }
            }
        }
        return stats
    }
}

struct MonthStats {
    var startBalance: Int64 = 0
    /// Termasuk transfer masuk (dipakai di detail kartu).
    var moneyIn: Int64 = 0
    var used: Int64 = 0
    /// Tanpa transfer internal (dipakai di ringkasan total).
    var realIncome: Int64 = 0
    var realSpending: Int64 = 0
}

@Model
final class LedgerEntry {
    var id: UUID = UUID()
    var amount: Int64 = 0
    var directionRaw: String = Direction.expense.rawValue
    var categoryRaw: String = SakuCore.Category.other.rawValue
    var merchant: String?
    var note: String?
    var date: Date = Date()
    var sourceRaw: String = EntrySource.manual.rawValue
    /// Teks notifikasi asli, disimpan untuk koreksi parser.
    var rawText: String?
    /// Sidik jari teks + tanggal notifikasi (duplikat pasti).
    var fingerprint: String?
    /// Sidik jari teks saja (untuk "kemungkinan duplikat").
    var textFingerprint: String?
    /// Nomor referensi dari notifikasi, jika ada.
    var reference: String?
    /// Dua entri dengan ID sama = satu transfer antar akun.
    var transferGroupID: UUID?
    /// Pembelian PayLater + entri bunganya berbagi planID dengan cicilannya.
    var planID: UUID?
    var account: Account?

    init(amount: Int64, direction: Direction, category: SakuCore.Category, merchant: String? = nil,
         note: String? = nil, date: Date = .now, source: EntrySource = .manual, account: Account?) {
        self.amount = amount
        self.directionRaw = direction.rawValue
        self.categoryRaw = category.rawValue
        self.merchant = merchant
        self.note = note
        self.date = date
        self.sourceRaw = source.rawValue
        self.account = account
    }

    var direction: Direction {
        get { Direction(rawValue: directionRaw) ?? .expense }
        set { directionRaw = newValue.rawValue }
    }

    var category: SakuCore.Category {
        get { SakuCore.Category(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var source: EntrySource { EntrySource(rawValue: sourceRaw) ?? .manual }
    var signedAmount: Int64 { direction == .income ? amount : -amount }
    var isTransfer: Bool { transferGroupID != nil }
    /// Perpindahan uang antar akun sendiri (bukan pemasukan/pengeluaran sungguhan).
    /// Biaya admin di grup transfer tetap dihitung sebagai pengeluaran.
    var isInternalMovement: Bool {
        isTransfer && [.transfer, .exchange, .debtPayment, .topUp].contains(category)
    }
    var title: String { merchant ?? note ?? category.displayName }
    var currency: Currency { account?.currency ?? .idr }
    func formatted(signed: Bool = false) -> String {
        currency.format(signed ? signedAmount : amount, signed: signed)
    }
}

/// Kurs valas: berapa Rupiah untuk 1 unit mata uang. Diisi manual atau otomatis dari transaksi tukar valas.
@Model
final class ExchangeRate {
    var code: String = "USD"
    var rupiahPerUnit: Double = 0
    var updatedAt: Date = Date()
    /// manual | exchange
    var sourceRaw: String = "manual"

    init(code: String, rupiahPerUnit: Double, updatedAt: Date = .now, source: String = "manual") {
        self.code = code
        self.rupiahPerUnit = rupiahPerUnit
        self.updatedAt = updatedAt
        self.sourceRaw = source
    }

    /// Simpan / perbarui kurs (satu baris per kode).
    @MainActor
    static func set(_ code: String, _ rate: Double, source: String, at date: Date = .now, in context: ModelContext) {
        guard rate > 0, code != "IDR" else { return }
        let all = (try? context.fetch(FetchDescriptor<ExchangeRate>())) ?? []
        if let existing = all.first(where: { $0.code == code }) {
            existing.rupiahPerUnit = rate
            existing.updatedAt = date
            existing.sourceRaw = source
        } else {
            context.insert(ExchangeRate(code: code, rupiahPerUnit: rate, updatedAt: date, source: source))
        }
    }
}

extension Array where Element == ExchangeRate {
    var table: [String: Double] { Dictionary(map { ($0.code, $0.rupiahPerUnit) }, uniquingKeysWith: { a, _ in a }) }
}

/// Satu cicilan PayLater / kartu kredit yang harus dibayar.
@Model
final class Installment {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Int64 = 0
    var dueDate: Date = Date()
    var isPaid: Bool = false
    var paidAt: Date?
    var planID: UUID = UUID()
    var index: Int = 1
    var count: Int = 1
    var account: Account?

    init(title: String, amount: Int64, dueDate: Date, planID: UUID, index: Int, count: Int, account: Account?) {
        self.title = title
        self.amount = amount
        self.dueDate = dueDate
        self.planID = planID
        self.index = index
        self.count = count
        self.account = account
    }

    var label: String { count > 1 ? "\(title) (\(index)/\(count))" : title }
}

/// Notifikasi yang belum bisa dicatat otomatis — menunggu dicek pengguna.
@Model
final class PendingCapture {
    var id: UUID = UUID()
    var providerRaw: String = Provider.other.rawValue
    var title: String?
    var body: String = ""
    var receivedAt: Date = Date()
    var reason: String = ""
    var fingerprint: String = ""
    var subtitle: String?
    var textFingerprint: String?
    /// review | possibleDuplicate | fragment
    var kindRaw: String = PendingKind.review.rawValue
    /// Hasil baca parser (jika ada) supaya bisa dicatat dengan satu ketukan.
    var parsedAmount: Int64?
    var parsedDirectionRaw: String?
    var parsedMerchant: String?
    var parsedCurrencyCode: String?
    /// Kunci pasangan untuk potongan transaksi (mis. "gopay-jago").
    var pairKey: String?

    init(provider: Provider, title: String?, body: String, receivedAt: Date, reason: String, fingerprint: String,
         kind: PendingKind = .review) {
        self.providerRaw = provider.rawValue
        self.title = title
        self.body = body
        self.receivedAt = receivedAt
        self.reason = reason
        self.fingerprint = fingerprint
        self.kindRaw = kind.rawValue
    }

    var provider: Provider { Provider(rawValue: providerRaw) ?? .other }
    var kind: PendingKind { PendingKind(rawValue: kindRaw) ?? .review }
    var parsedDirection: Direction? { parsedDirectionRaw.flatMap(Direction.init(rawValue:)) }

    var fullText: String {
        [title, subtitle, body].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Potongan transaksi yang masih menunggu pasangannya.
    var fragment: PaymentFragment? {
        guard kind == .fragment, let pairKey else { return nil }
        if let parsedAmount { return PaymentFragment(part: .amount(parsedAmount), pairKey: pairKey) }
        if let parsedMerchant { return PaymentFragment(part: .merchant(parsedMerchant), pairKey: pairKey) }
        return nil
    }
}

enum PendingKind: String, Codable {
    case review, possibleDuplicate, fragment
}

enum AppModel {
    @MainActor static let container: ModelContainer = {
        let schema = Schema([Account.self, LedgerEntry.self, Installment.self, PendingCapture.self, ExchangeRate.self])
        do {
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema))
        } catch {
            fatalError("Gagal membuka database: \(error)")
        }
    }()
}
