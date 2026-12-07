import Foundation

/// Mata uang. Semua nominal disimpan sebagai Int64 dalam SATUAN TERKECIL mata uang akunnya
/// (Rupiah: rupiah utuh, USD: sen, JPY: yen). Dengan begitu data lama (Rupiah) tetap sah.
public struct Currency: Hashable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let fractionDigits: Int

    public var id: String { code }
    public var isRupiah: Bool { code == "IDR" }

    public init(code: String, name: String, fractionDigits: Int) {
        self.code = code
        self.name = name
        self.fractionDigits = fractionDigits
    }

    public static let idr = Currency(code: "IDR", name: "Rupiah", fractionDigits: 0)

    /// Mata uang valas yang umum di bank Indonesia. Daftar bebas — bukan daftar resmi bank mana pun.
    public static let all: [Currency] = [
        idr,
        Currency(code: "USD", name: "Dolar Amerika", fractionDigits: 2),
        Currency(code: "SGD", name: "Dolar Singapura", fractionDigits: 2),
        Currency(code: "JPY", name: "Yen Jepang", fractionDigits: 0),
        Currency(code: "EUR", name: "Euro", fractionDigits: 2),
        Currency(code: "AUD", name: "Dolar Australia", fractionDigits: 2),
        Currency(code: "GBP", name: "Pound Inggris", fractionDigits: 2),
        Currency(code: "CNY", name: "Yuan Tiongkok", fractionDigits: 2),
        Currency(code: "HKD", name: "Dolar Hong Kong", fractionDigits: 2),
        Currency(code: "SAR", name: "Riyal Saudi", fractionDigits: 2),
        Currency(code: "MYR", name: "Ringgit Malaysia", fractionDigits: 2),
        Currency(code: "KRW", name: "Won Korea", fractionDigits: 0),
        Currency(code: "THB", name: "Baht Thailand", fractionDigits: 2),
        Currency(code: "CHF", name: "Franc Swiss", fractionDigits: 2),
        Currency(code: "NZD", name: "Dolar Selandia Baru", fractionDigits: 2),
        Currency(code: "CAD", name: "Dolar Kanada", fractionDigits: 2),
    ]

    public static func find(_ code: String) -> Currency {
        let upper = code.uppercased()
        return all.first { $0.code == upper } ?? Currency(code: upper, name: upper, fractionDigits: 2)
    }

    var scale: Int64 { (0..<fractionDigits).reduce(1) { acc, _ in acc * 10 } }

    /// 12.5 USD → 1250 (sen).
    public func minorUnits(fromMajor value: Double) -> Int64 {
        Int64((value * Double(scale)).rounded())
    }

    /// 1250 (sen) → 12.5
    public func majorValue(_ minor: Int64) -> Double {
        Double(minor) / Double(scale)
    }

    /// Format gaya Indonesia: "Rp1.250.000", "USD 1.250,50", "JPY 12.000".
    public func format(_ minor: Int64, signed: Bool = false) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.decimalSeparator = ","
        f.minimumFractionDigits = fractionDigits
        f.maximumFractionDigits = fractionDigits
        let number = f.string(from: NSNumber(value: majorValue(abs(minor)))) ?? "\(abs(minor))"
        let sign = minor < 0 ? "−" : (signed && minor > 0 ? "+" : "")
        return isRupiah ? "\(sign)Rp\(number)" : "\(sign)\(code) \(number)"
    }
}

/// Konversi valas ↔ Rupiah. Kurs = berapa Rupiah untuk 1 unit mata uang asing.
public enum FX {
    public static func toRupiah(_ minor: Int64, _ currency: Currency, rate: Double) -> Int64 {
        if currency.isRupiah { return minor }
        return Int64((currency.majorValue(minor) * rate).rounded())
    }

    /// Kurs tersirat dari transaksi tukar valas: bayar Rp1.580.000 dapat USD 100,00 → 15.800.
    public static func impliedRate(rupiah: Int64, foreignMinor: Int64, _ currency: Currency) -> Double? {
        let major = currency.majorValue(foreignMinor)
        guard major > 0, rupiah > 0 else { return nil }
        return Double(rupiah) / major
    }
}
