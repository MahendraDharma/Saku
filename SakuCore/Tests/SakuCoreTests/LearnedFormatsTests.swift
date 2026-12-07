import Foundation
import Testing
@testable import SakuCore

// Teks di bawah ditulis ulang mengikuti FORMAT notifikasi yang didokumentasikan KAYA (MIT)
// dan pola parser Lumi/Catet.in; nominal, merchant, dan nomor adalah karangan.

private func parse(_ p: Provider, _ body: String, title: String? = nil) -> ParseOutcome {
    NotificationParser.parse(NotificationInput(provider: p, title: title, body: body))
}

private func tx(_ o: ParseOutcome) -> ParsedNotification? {
    if case let .transaction(t) = o { return t }
    return nil
}

@Suite struct SafetyFilterTests {
    @Test(arguments: [
        "Kode OTP kamu 123456. Jangan berikan kode ini ke siapa pun.",
        "Kode verifikasi BCA: 998877 untuk transaksi Rp250.000",
        "JANGAN BAGIKAN KODE 4455 kepada siapapun",
    ])
    func otpNeverParsed(body: String) {
        #expect(parse(.bca, body) == .ignored(.otp))
    }

    @Test func failedAndPending() {
        #expect(parse(.gopay, "Pembayaran Rp25.000 ke Toko A gagal") == .ignored(.failed))
        #expect(parse(.bca, "Transfer Rp100.000 tidak berhasil") == .ignored(.failed))
        #expect(parse(.dana, "Kami lagi memproses pengiriman Rp50.000") == .ignored(.pending))
        // Refund menyebut "dibatalkan" tapi tetap uang masuk.
        let refund = tx(parse(.shopeepay, "Pesanan dibatalkan. Refund Rp45.000 sudah dikembalikan ke ShopeePay"))
        #expect(refund?.direction == .income)
        #expect(refund?.amount == 45_000)
    }

    @Test func promoVariants() {
        #expect(parse(.gopay, "Check-in hari ini & klaim hadiah GoPay Coins!") == .ignored(.promo))
        #expect(parse(.shopeepay, "Voucher gratis ongkir s/d Rp20.000 buat kamu", title: "Jangan sampai kelewatan")
                == .ignored(.promo))
        // Promo yang diterapkan pada transaksi nyata tetap dicatat.
        let real = tx(parse(.ovo, "Pembayaran Rp30.000 di Kopi Sore berhasil. Promo hemat diterapkan."))
        #expect(real?.amount == 30_000)
    }

    @Test func balanceIsNotTransactionAmount() throws {
        let t = try #require(tx(parse(.bca, "Transaksi Debit Rp50.000 di KOPI SENJA tgl 01/12 12:34. Saldo Rp1.250.000")))
        #expect(t.amount == 50_000)
        #expect(t.balanceAfter == 1_250_000)
        #expect(t.merchant == "KOPI SENJA")
        // "Top up saldo Rp100.000" → nominal transaksi, bukan saldo.
        let topup = try #require(tx(parse(.gopay, "Top up saldo Rp100.000 berhasil")))
        #expect(topup.amount == 100_000)
        #expect(topup.direction == .income)
    }

    @Test func labeledPartyAndReference() throws {
        let t = try #require(tx(parse(.bca, "Transfer masuk Rp200.000 berhasil. Pengirim: BUDI SANTOSO No. Ref: 2026AB1234")))
        #expect(t.direction == .income)
        #expect(t.merchant == "BUDI SANTOSO")
        #expect(t.reference == "2026AB1234")
    }
}

@Suite struct TemplateTests {
    @Test func gopayBayar() throws {
        let t = try #require(tx(parse(.gopay, "Kamu sudah bayar Rp12.000 ke Warung Bu Sri.")))
        #expect(t.amount == 12_000)
        #expect(t.merchant == "Warung Bu Sri")
        #expect(t.template == "gopay.bayar")

        let viaJago = try #require(tx(parse(.gopay, "Kamu sudah bayar Rp37.000 ke Bakmi Ayam pake GoPay Tabungan by Jago.")))
        #expect(viaJago.merchant == "Bakmi Ayam")
    }

    @Test func gopayJagoFragmentsPair() throws {
        let merchant = parse(.gopay, "Kamu berhasil membayar transaksimu di Sate Pak Kumis - GoPay")
        let amount = parse(.jago, "You've paid Rp37.000 with GoPay")
        guard case let .fragment(m) = merchant, case let .fragment(a) = amount else {
            Issue.record("harus menjadi fragment: \(merchant) / \(amount)"); return
        }
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let paired = try #require(FragmentPairing.pair(a, at: t0.addingTimeInterval(5),
                                                       with: [.init(fragment: m, receivedAt: t0)]))
        #expect(paired.amount == 37_000)
        #expect(paired.merchant == "Sate Pak Kumis")
        // Di luar jendela 120 detik → tidak dipasangkan.
        #expect(FragmentPairing.pair(a, at: t0.addingTimeInterval(300), with: [.init(fragment: m, receivedAt: t0)]) == nil)
    }

    @Test func jagoInternalIgnored() {
        #expect(parse(.jago, "You've received Rp500.000") == .ignored(.intermediate))
        #expect(parse(.gopay, "Kamu berhasil transfer ke Tabungan by Jago Rp50.000") == .ignored(.intermediate))
    }

    @Test func brimoTransferAndBriva() throws {
        let t = try #require(tx(parse(.bri,
            "Transfer dari XXXX3507 dengan nomor rekening tujuan XXXX0509 sebesar Rp31.000,00 BERHASIL")))
        #expect(t.amount == 31_000)
        #expect(t.counterpartyNumber == "XXXX0509")
        #expect(t.template == "brimo.transfer")

        let va = try #require(tx(parse(.bri, "Pembayaran BRIVA 8877012345678 sebesar Rp100.000 berhasil")))
        #expect(va.counterpartyNumber == "8877012345678")
        #expect(va.direction == .expense)
    }

    @Test func tokopediaCardWithDate() throws {
        let t = try #require(tx(parse(.creditCard,
            "Ada transaksi pakai Tokopedia Card kamu senilai Rp150.000 di TOKO BUKU pada 05/12 pukul 10:00")))
        #expect(t.amount == 150_000)
        #expect(t.merchant == "TOKO BUKU")
        #expect(t.dayMonth == DayMonth(day: 5, month: 12))

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        let jan2 = cal.date(from: DateComponents(year: 2027, month: 1, day: 2))!
        let resolved = try #require(DateInference.resolve(DayMonth(day: 30, month: 12), reference: jan2, calendar: cal))
        #expect(cal.component(.year, from: resolved) == 2026)
    }

    @Test func qrisReceivedOnEwallet() throws {
        let t = try #require(tx(parse(.gopay, "Pembayaran QRIS sebesar Rp20.000 diterima di Kedai Kita")))
        #expect(t.direction == .income)
        #expect(t.template == "qris.received")
    }
}

@Suite struct DuplicatePolicyTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func sameNotificationTwiceIsExact() {
        let exact = Fingerprint.make(provider: .gopay, text: "a", postedAt: t0)
        let text = Fingerprint.make(provider: .gopay, text: "a")
        let v = DuplicatePolicy.verdict(exactFingerprint: exact, textFingerprint: text, at: t0, hasPostedDate: true,
                                        existing: [(exact, text, t0)])
        #expect(v == .exactDuplicate)
    }

    @Test func identicalPurchasesAreNotDropped() {
        let text = Fingerprint.make(provider: .gopay, text: "a")
        let first = Fingerprint.make(provider: .gopay, text: "a", postedAt: t0)
        let soon = t0.addingTimeInterval(30)
        let later = t0.addingTimeInterval(3600)
        let soonFP = Fingerprint.make(provider: .gopay, text: "a", postedAt: soon)
        let laterFP = Fingerprint.make(provider: .gopay, text: "a", postedAt: later)
        #expect(soonFP != first)
        #expect(DuplicatePolicy.verdict(exactFingerprint: soonFP, textFingerprint: text, at: soon, hasPostedDate: true,
                                        existing: [(first, text, t0)]) == .possibleDuplicate)
        #expect(DuplicatePolicy.verdict(exactFingerprint: laterFP, textFingerprint: text, at: later, hasPostedDate: true,
                                        existing: [(first, text, t0)]) == .new)
        // Tanpa tanggal notifikasi → selalu minta dicek.
        #expect(DuplicatePolicy.verdict(exactFingerprint: text, textFingerprint: text, at: later, hasPostedDate: false,
                                        existing: [(first, text, t0)]) == .possibleDuplicate)
    }
}
