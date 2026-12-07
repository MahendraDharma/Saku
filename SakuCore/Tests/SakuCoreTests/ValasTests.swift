import Foundation
import Testing
@testable import SakuCore

@Suite struct ValasTests {
    let usd = Currency.find("USD")
    let jpy = Currency.find("JPY")

    @Test func formatting() {
        #expect(Currency.idr.format(1_250_000) == "Rp1.250.000")
        #expect(usd.format(125_050) == "USD 1.250,50")
        #expect(usd.format(-500, signed: true) == "−USD 5,00")
        #expect(jpy.format(12_000) == "JPY 12.000")
    }

    @Test func minorUnits() {
        #expect(AmountParser.parseMinor("1,250.50", fractionDigits: 2) == 125_050)
        #expect(AmountParser.parseMinor("1.250,5", fractionDigits: 2) == 125_050)
        #expect(AmountParser.parseMinor("12", fractionDigits: 2) == 1_200)
        #expect(AmountParser.parseMinor("0.125", fractionDigits: 2) == 12_500) // "0.125" = ribuan → 125
        #expect(AmountParser.parseMinor("10.005,559", fractionDigits: 2) == 1_000_556)
        #expect(usd.minorUnits(fromMajor: 12.5) == 1_250)
    }

    @Test func findsForeignAmounts() {
        let a = AmountParser.foreignAmounts(in: "Debit USD 25.00 di AMAZON. Saldo USD 1,000.00")
        #expect(a.map(\.minor) == [2_500, 100_000])
        #expect(a.map(\.isBalance) == [false, true])
        #expect(AmountParser.foreignAmounts(in: "Bayar US$12.5 dan S$20").map(\.currency.code) == ["USD", "SGD"])
        #expect(AmountParser.foreignAmounts(in: "Total 100.00 USD").first?.minor == 10_000)
        #expect(AmountParser.foreignAmounts(in: "Kurs Rp15.800 USD").isEmpty)
    }

    @Test func conversion() {
        #expect(FX.toRupiah(10_000, usd, rate: 15_800) == 1_580_000)
        #expect(FX.toRupiah(1_000, jpy, rate: 105.5) == 105_500)
        #expect(FX.impliedRate(rupiah: 1_580_000, foreignMinor: 10_000, usd) == 15_800)
    }

    @Test func foreignAccountNotification() throws {
        guard case let .transaction(t) = NotificationParser.parse(NotificationInput(
            provider: .bca, body: "Transaksi debit USD 25,00 di STEAM GAMES berhasil. Saldo USD 975,00")) else {
            Issue.record("harus transaksi"); return
        }
        #expect(t.currencyCode == "USD")
        #expect(t.amount == 2_500)
        #expect(t.balanceAfter == 97_500)
        #expect(t.direction == .expense)
    }

    @Test func exchangeNotification() throws {
        guard case let .transaction(t) = NotificationParser.parse(NotificationInput(
            provider: .bca, body: "Pembelian valas USD 100,00 berhasil. Didebit Rp1.580.000 kurs 15.800")) else {
            Issue.record("harus transaksi"); return
        }
        #expect(t.currencyCode == "IDR")
        #expect(t.amount == 1_580_000)
        #expect(t.direction == .expense)
        #expect(t.exchangeLeg == ExchangeLeg(currencyCode: "USD", amount: 10_000))
    }

    @Test func matcherIgnoresDifferentCurrency() {
        let t0 = Date()
        let a = TransactionSnapshot(id: UUID(), accountID: UUID(), amount: 10_000, direction: .expense,
                                    date: t0, isTransfer: false, currencyCode: "IDR")
        let b = TransactionSnapshot(id: UUID(), accountID: UUID(), amount: 10_000, direction: .income,
                                    date: t0, isTransfer: false, currencyCode: "USD")
        #expect(TransferMatcher.match(for: a, among: [b]) == nil)
    }
}
