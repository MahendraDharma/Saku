import Foundation
import Testing
@testable import SakuCore

// Catatan: teks notifikasi di bawah adalah contoh buatan, bukan format resmi
// aplikasi bank/e-wallet. Ganti/tambah dengan contoh asli saat tersedia.

@Suite struct AmountParserTests {
    @Test(arguments: [
        ("Rp15.000", Int64(15_000)),
        ("Rp 1.250.000,00", 1_250_000),
        ("IDR 15,000.00", 15_000),
        ("Rp1.250.000,50", 1_250_001),
        ("Rp 50.000.", 50_000),
        ("Rp15.00", 15),
        ("Rp 250", 250),
        ("rp. 99.999", 99_999),
    ])
    func parses(text: String, expected: Int64) {
        #expect(AmountParser.firstAmount(in: text) == expected)
    }

    @Test func noCurrencyMeansNoAmount() {
        #expect(AmountParser.firstAmount(in: "Kode OTP 123456") == nil)
    }

    @Test func findsAllAmounts() {
        #expect(AmountParser.allAmounts(in: "Bayar Rp10.000 biaya Rp1.000") == [10_000, 1_000])
    }
}

@Suite struct NotificationParserTests {
    @Test func bankExpenseWithMerchant() throws {
        let p = try #require(NotificationParser.parse(
            title: "Transaksi Berhasil",
            body: "Pembayaran QRIS sebesar Rp25.000 di Kopi Kenangan berhasil.",
            provider: .bca))
        #expect(p.amount == 25_000)
        #expect(p.direction == .expense)
        #expect(p.merchant == "Kopi Kenangan")
        #expect(p.confidence >= 0.6)
    }

    @Test func incomingTransfer() throws {
        let p = try #require(NotificationParser.parse(
            title: nil, body: "Dana masuk Rp600.000 dari BUDI SANTOSO", provider: .blu))
        #expect(p.direction == .income)
        #expect(p.amount == 600_000)
        #expect(p.merchant == "BUDI SANTOSO")
    }

    @Test func topUpIsIncomeOnEwalletExpenseOnBank() throws {
        let wallet = try #require(NotificationParser.parse(
            title: nil, body: "Top up Rp100.000 berhasil", provider: .gopay))
        #expect(wallet.direction == .income)
        #expect(wallet.isTopUp)

        let bank = try #require(NotificationParser.parse(
            title: nil, body: "Top up GoPay Rp101.000 berhasil", provider: .bca))
        #expect(bank.direction == .expense)
    }

    @Test func promoIsIgnored() {
        #expect(NotificationParser.parse(
            title: "Promo!", body: "Dapatkan cashback hingga Rp50.000 hari ini", provider: .ovo) == nil)
    }

    @Test func ambiguousHasLowConfidence() throws {
        let p = try #require(NotificationParser.parse(title: nil, body: "Rp10.000 Toko Sinar", provider: .dana))
        #expect(p.confidence < 0.6)
        // Hanya info saldo → bukan transaksi.
        #expect(NotificationParser.parse(title: nil, body: "Saldo Rp10.000", provider: .dana) == nil)
    }
}

@Suite struct CategorizerTests {
    @Test func merchants() {
        #expect(Categorizer.category(merchant: "Indomaret Sudirman", text: "", direction: .expense, isTopUp: false) == .groceries)
        #expect(Categorizer.category(merchant: "GrabFood", text: "", direction: .expense, isTopUp: false) == .food)
        #expect(Categorizer.category(merchant: "Gojek", text: "", direction: .expense, isTopUp: false) == .transport)
        #expect(Categorizer.category(merchant: "Toko Listrik Jaya", text: "", direction: .expense, isTopUp: false) == .bills)
    }

    @Test func wordBoundary() {
        // "tri" (operator) tidak boleh cocok dengan "distribusi".
        #expect(!Categorizer.containsWord("pt distribusi", "tri"))
        #expect(Categorizer.containsWord("isi pulsa tri", "tri"))
    }

    @Test func paylaterMentionDependsOnAccount() {
        let text = "Pembayaran tagihan Kredivo Rp300.000"
        #expect(Categorizer.category(merchant: nil, text: text, direction: .expense, isTopUp: false) == .debtPayment)
        #expect(Categorizer.category(merchant: nil, text: text, direction: .expense, isTopUp: false,
                                     isLiabilityAccount: true) != .debtPayment)
    }
}

@Suite struct TransferMatcherTests {
    let bca = UUID(), gopay = UUID(), ovo = UUID()
    let now = Date()

    func snap(_ account: UUID, _ amount: Int64, _ dir: Direction, _ offset: TimeInterval = 0) -> TransactionSnapshot {
        TransactionSnapshot(id: UUID(), accountID: account, amount: amount, direction: dir,
                            date: now.addingTimeInterval(offset), isTransfer: false)
    }

    @Test func topUpWithAdminFee() {
        let bankOut = snap(bca, 101_000, .expense, -30)
        let walletIn = snap(gopay, 100_000, .income)
        #expect(TransferMatcher.match(for: walletIn, among: [bankOut]) == bankOut)
    }

    @Test func rejectsOutsideWindowOrFee() {
        let walletIn = snap(gopay, 100_000, .income)
        #expect(TransferMatcher.match(for: walletIn, among: [snap(bca, 100_000, .expense, -3600)]) == nil)
        #expect(TransferMatcher.match(for: walletIn, among: [snap(bca, 110_000, .expense)]) == nil)
        #expect(TransferMatcher.match(for: walletIn, among: [snap(gopay, 100_000, .expense)]) == nil)
    }

    @Test func picksClosestInTime() {
        let near = snap(bca, 100_000, .expense, -10)
        let far = snap(ovo, 100_000, .expense, -600)
        #expect(TransferMatcher.match(for: snap(gopay, 100_000, .income), among: [far, near]) == near)
    }
}

@Suite struct InstallmentPlannerTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        return c
    }

    func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    @Test func flatInterestAndRemainder() {
        let plan = InstallmentPlanner.plan(principal: 1_000_000, months: 3, monthlyInterestPercent: 2.95,
                                           firstDueDate: date(2027, 1, 5), calendar: calendar)
        #expect(plan.count == 3)
        #expect(plan.map(\.amount).reduce(0, +) == 1_088_500)
        #expect(plan[0].dueDate == date(2027, 1, 5))
        #expect(plan[2].dueDate == date(2027, 3, 5))
    }

    @Test func zeroInterestSplitsEvenly() {
        let plan = InstallmentPlanner.plan(principal: 100_000, months: 3, monthlyInterestPercent: 0,
                                           firstDueDate: date(2027, 1, 1), calendar: calendar)
        #expect(plan.map(\.amount) == [33_333, 33_333, 33_334])
    }

    @Test func firstDueDateClampsShortMonths() {
        #expect(InstallmentPlanner.firstDueDate(afterPurchase: date(2027, 1, 20), dueDay: 31, calendar: calendar)
                == date(2027, 2, 28))
        #expect(InstallmentPlanner.firstDueDate(afterPurchase: date(2026, 12, 8), dueDay: 5, calendar: calendar)
                == date(2027, 1, 5))
    }
}

@Suite struct FingerprintTests {
    @Test func stableAndWhitespaceInsensitive() {
        let a = Fingerprint.make(provider: .bca, text: "Bayar  Rp10.000\n di X")
        let b = Fingerprint.make(provider: .bca, text: "bayar rp10.000 di x")
        #expect(a == b)
        #expect(a != Fingerprint.make(provider: .blu, text: "bayar rp10.000 di x"))
    }
}

@Suite struct MyBCADiaryTests {
    // Contoh asli dari iPhone pengguna (2026-12-08), app myBCA, judul "Financial Diary".
    @Test func spentAccountTransfer() throws {
        let outcome = NotificationParser.parse(NotificationInput(
            provider: .bca, title: "Financial Diary",
            body: "You spent IDR 200,360.00 at Account Transfer."))
        guard case let .transaction(p) = outcome else { Issue.record("bukan transaksi: \(outcome)"); return }
        #expect(p.amount == 200_360)
        #expect(p.direction == .expense)
        #expect(p.merchant == "Transfer keluar")
        #expect(p.confidence >= 0.9)
        #expect(p.template == "mybca.diary.spent")
        #expect(Categorizer.category(merchant: p.merchant, text: "You spent IDR 200,360.00 at Account Transfer.",
                                     direction: .expense, isTopUp: false) == .transfer)
    }

    @Test func spentAtMerchant() throws {
        let p = try #require(NotificationParser.parse(
            title: "Financial Diary", body: "You spent IDR 45,000.00 at Indomaret.", provider: .bca))
        #expect(p.amount == 45_000)
        #expect(p.merchant == "Indomaret")
    }

    // Contoh asli (2026-12-08): kategori "Miscellaneous" bukan nama merchant.
    @Test func receivedMiscellaneousCategory() throws {
        let p = try #require(NotificationParser.parse(
            title: "Financial Diary", body: "You received IDR 200,360.00 at Miscellaneous category.", provider: .bca))
        #expect(p.amount == 200_360)
        #expect(p.direction == .income)
        #expect(p.merchant == nil)
        #expect(p.template == "mybca.diary.received")
    }

    @Test func spentNamedCategoryDropsSuffix() throws {
        let p = try #require(NotificationParser.parse(
            title: "Financial Diary", body: "You spent IDR 30,000.00 at Food & Beverage category.", provider: .bca))
        #expect(p.merchant == "Food & Beverage")
    }

    @Test func genericSpentKeywordIsExpense() throws {
        let p = try #require(NotificationParser.parse(
            title: nil, body: "You spent Rp12.000 on coffee", provider: .other))
        #expect(p.direction == .expense)
        #expect(p.confidence >= 0.6)
    }
}

@Suite struct BluTests {
    // Contoh asli dari iPhone pengguna (2026-12-08), app blu.
    @Test func incomingFunds() throws {
        let p = try #require(NotificationParser.parse(
            title: "Kamu Menerima Dana Nih!",
            body: "Hore! Ada dana masuk Rp 200.000 dari FLIPTECH LENTERA INSPIRASI PERTIWI PT", provider: .blu))
        #expect(p.amount == 200_000)
        #expect(p.direction == .income)
        #expect(p.merchant == "FLIPTECH LENTERA INSPIRASI PERTIWI PT")
        #expect(p.confidence >= 0.6)
    }
}

@Suite struct AutomationLogTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func run(_ p: Provider, minutesAgo: Double, _ r: AutomationRun.Result = .recorded) -> AutomationRun {
        AutomationRun(provider: p, date: now.addingTimeInterval(-minutesAgo * 60), result: r, summary: "x")
    }

    @Test func healthStates() {
        var log = AutomationLog()
        #expect(log.health(for: .bca, now: now) == .never)
        log.append(run(.bca, minutesAgo: 5))
        #expect(log.health(for: .bca, now: now) == .active(lastRun: now.addingTimeInterval(-300)))
        #expect(log.health(for: .gopay, now: now) == .never)
        log.append(run(.gopay, minutesAgo: 60 * 24 * 10))
        if case .quiet = log.health(for: .gopay, now: now) {} else { Issue.record("harus quiet") }
        // Tanpa sumber = gabungan: yang terbaru (BCA) aktif.
        if case .active = log.health(now: now) {} else { Issue.record("harus active") }
        #expect(log.providers == [.bca, .gopay])
    }

    @Test func ringBufferKeepsNewest() {
        var log = AutomationLog()
        for i in 0..<(AutomationLog.limit + 10) { log.append(run(.bca, minutesAgo: Double(1000 - i))) }
        #expect(log.runs.count == AutomationLog.limit)
        #expect(log.runs.first?.date == now.addingTimeInterval(-Double(1000 - (AutomationLog.limit + 9)) * 60))
    }

    @Test func firstRunAfterStart() {
        var log = AutomationLog()
        log.append(run(.bca, minutesAgo: 30))
        let start = now.addingTimeInterval(-10 * 60)
        #expect(log.firstRun(after: start) == nil)
        log.append(run(.bca, minutesAgo: 2, .ignored))
        log.append(run(.bca, minutesAgo: 1))
        #expect(log.firstRun(after: start)?.result == .ignored)
    }

    @Test func roundTripsAsJSON() {
        var log = AutomationLog()
        log.append(run(.ovo, minutesAgo: 1, .review))
        #expect(AutomationLog.decode(log.encoded()) == log)
        #expect(AutomationLog.decode(nil) == AutomationLog())
    }
}

@Suite struct LearnedPatternTests {
    let sentTitle = "Kamu Berhasil Mengirimkan Dana!"

    @Test func shapeHidesAmountNameAndNumbers() {
        let a = NotificationShape.make(provider: .blu, title: sentTitle,
                                       body: "Transfer Rp 5.000 ke MAHENDRA DHARMA PUTRA berhasil")
        let b = NotificationShape.make(provider: .blu, title: sentTitle,
                                       body: "Transfer Rp 1.250.000 ke BUDI SANTOSO berhasil")
        #expect(a == b)
        #expect(a == "blu | kamu berhasil mengirimkan dana! | transfer <rp> ke <nama> berhasil")
        #expect(!a.contains("5.000") && !a.contains("mahendra"))
        let masked = NotificationShape.make(provider: .bca, title: "Financial Diary",
            body: "You received IDR 5,000.00 from Mahe**ra ***rma *u at Account Transfer category.")
        #expect(masked == "bca | financial diary | you received <rp> from <nama> at account transfer category.")
    }

    @Test func otpDigitsNeverStored() {
        let s = NotificationShape.make(provider: .bca, title: nil, body: "Kode OTP 482913 jangan diberikan")
        #expect(!s.contains("482913"))
    }

    @Test func learnsAndAppliesOnlyWhenUnsure() {
        var memory = LearnedPatterns()
        let shape = NotificationShape.make(provider: .other, title: "Info", body: "Mutasi Rp 10.000 ke ABC")
        memory.learn(shape: shape, direction: .expense)
        let unsure = ParsedNotification(amount: 10_000, direction: .income, merchant: nil, confidence: 0.4)
        let applied = memory.apply(to: unsure, shape: shape, minimumConfidence: 0.6)
        #expect(applied.direction == .expense)
        #expect(applied.confidence >= 0.6)
        #expect(applied.template == "learned")
        let sure = ParsedNotification(amount: 10_000, direction: .income, merchant: nil, confidence: 0.9)
        #expect(memory.apply(to: sure, shape: shape, minimumConfidence: 0.6).direction == .income)
    }

    @Test func latestAnswerWinsAndOtherProvidersIgnored() {
        var memory = LearnedPatterns()
        let shape = NotificationShape.make(provider: .bni, title: nil, body: "Dana Rp 1 ke ABC")
        memory.learn(shape: shape, direction: .expense)
        memory.learn(shape: shape, direction: .income)
        #expect(memory.direction(for: shape) == .income)
        #expect(memory.rules.count == 1)
        let other = NotificationShape.make(provider: .bri, title: nil, body: "Dana Rp 1 ke ABC")
        #expect(memory.direction(for: other) == nil)
        let round = LearnedPatterns.decode(memory.encoded())
        #expect(round == memory)
    }
}

@Suite struct BluSentAndBCAFromTests {
    @Test func bluSent() throws {
        let p = try #require(NotificationParser.parse(title: "Kamu Berhasil Mengirimkan Dana!",
            body: "Transfer Rp 5.000 ke MAHENDRA DHARMA PUTRA berhasil", provider: .blu))
        #expect(p.amount == 5_000)
        #expect(p.direction == .expense)
        #expect(p.merchant == "MAHENDRA DHARMA PUTRA")
        #expect(p.confidence >= 0.9)
    }

    @Test func bcaReceivedFrom() throws {
        let p = try #require(NotificationParser.parse(title: "Financial Diary",
            body: "You received IDR 5,000.00 from Mahe**ra ***rma *u at Account Transfer category.", provider: .bca))
        #expect(p.amount == 5_000)
        #expect(p.direction == .income)
        #expect(p.merchant == "Mahe**ra ***rma *u")
    }
}

@Suite struct LearnedPatternMergeTests {
    @Test func mergeRestoresMissingAndKeepsNewerLocal() {
        let old = Date(timeIntervalSince1970: 1_000)
        let new = Date(timeIntervalSince1970: 2_000)
        var local = LearnedPatterns()
        local.learn(shape: "bca | a", direction: .income, at: new)
        local.merge([
            .init(shape: "bca | a", direction: .expense, updatedAt: old),   // HP lebih baru → tetap income
            .init(shape: "blu | b", direction: .expense, updatedAt: old),   // belum ada → dipulihkan
        ])
        #expect(local.direction(for: "bca | a") == .income)
        #expect(local.direction(for: "blu | b") == .expense)
        local.merge([.init(shape: "bca | a", direction: .expense, updatedAt: Date(timeIntervalSince1970: 3_000))])
        #expect(local.direction(for: "bca | a") == .expense)
    }
}
