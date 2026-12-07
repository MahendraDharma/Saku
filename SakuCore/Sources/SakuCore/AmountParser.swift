import Foundation

/// Membaca nominal rupiah dari teks: "Rp15.000", "Rp 1.250.000,00", "IDR 15,000.00".
public enum AmountParser {

    /// Nominal pertama yang diawali "Rp" atau "IDR".
    public static func firstAmount(in text: String) -> Int64? {
        allAmounts(in: text).first
    }

    public static func allAmounts(in text: String) -> [Int64] {
        classifiedAmounts(in: text).map(\.value)
    }

    public struct Found: Sendable, Equatable {
        public var value: Int64
        /// True jika nominal ini saldo/sisa limit ("Saldo GoPay Rp100.000"), bukan nilai transaksi.
        public var isBalance: Bool
    }

    /// Semua nominal beserta penanda apakah itu saldo. Notifikasi bank sering menyebut
    /// saldo akhir setelah nominal transaksi; saldo tidak boleh dikira nilai transaksi.
    public static func classifiedAmounts(in text: String) -> [Found] {
        let regex = #/(?:rp\.?|idr)\s*([0-9][0-9.,]*)/#.ignoresCase()
        return text.matches(of: regex).compactMap { match in
            guard let value = parseNumber(String(match.output.1)) else { return nil }
            let start = text.index(match.range.lowerBound, offsetBy: -28, limitedBy: text.startIndex) ?? text.startIndex
            let prefix = text[start..<match.range.lowerBound].lowercased()
            return Found(value: value, isBalance: isBalancePrefix(prefix))
        }
    }

    static func isBalancePrefix(_ prefix: String) -> Bool {
        if prefix.contains("sisa limit") || prefix.contains("limit tersedia") { return true }
        guard let r = prefix.range(of: "saldo", options: .backwards) else { return false }
        let before = prefix[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
        // "Top up saldo Rp100.000" / "isi saldo Rp..." adalah transaksi, bukan saldo.
        let verbs = ["isi", "top up", "topup", "top-up", "tambah", "kirim"]
        if verbs.contains(where: { before.hasSuffix($0) }) { return false }
        // "Rp50.000 ... Saldo Rp1.250.000" → saldo hanya jika tidak ada nominal lain di antaranya.
        let after = prefix[r.upperBound...]
        return !after.contains("rp")
    }

    /// Nominal valas: "USD 1,250.50", "US$12.5", "S$20", "100.00 USD", "JPY 12.000".
    /// Nilai dalam satuan terkecil mata uangnya (sen untuk USD).
    public struct ForeignFound: Sendable, Equatable {
        public var currency: Currency
        public var minor: Int64
        public var isBalance: Bool
    }

    public static func foreignAmounts(in text: String) -> [ForeignFound] {
        let codes = Currency.all.filter { !$0.isRupiah }.map(\.code).joined(separator: "|")
        let patterns = [
            "\\b(\(codes)|US\\$|S\\$|A\\$|HK\\$)\\s?([0-9][0-9.,]*)",
            "(?<![0-9.,A-Za-z])([0-9][0-9.,]*)\\s?(\(codes))\\b",
        ]
        var found: [(Range<String.Index>, ForeignFound)] = []
        for (i, pattern) in patterns.enumerated() {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let whole = Range(m.range, in: text),
                      let r1 = Range(m.range(at: 1), in: text), let r2 = Range(m.range(at: 2), in: text)
                else { continue }
                if found.contains(where: { $0.0.overlaps(whole) }) { continue }
                let (symbol, number) = i == 0 ? (text[r1], text[r2]) : (text[r2], text[r1])
                let currency = Currency.find(symbolToCode(String(symbol)))
                guard let minor = parseMinor(String(number), fractionDigits: currency.fractionDigits), minor > 0
                else { continue }
                let start = text.index(whole.lowerBound, offsetBy: -28, limitedBy: text.startIndex) ?? text.startIndex
                let prefix = text[start..<whole.lowerBound].lowercased()
                // "Rp15.800 USD" → itu nominal Rupiah, bukan valas.
                let trimmed = prefix.trimmingCharacters(in: .whitespaces)
                if i == 1, trimmed.hasSuffix("rp") || trimmed.hasSuffix("rp.") || trimmed.hasSuffix("idr") { continue }
                found.append((whole, ForeignFound(currency: currency, minor: minor,
                                                  isBalance: isBalancePrefix(prefix))))
            }
        }
        return found.sorted { $0.0.lowerBound < $1.0.lowerBound }.map(\.1)
    }

    static func symbolToCode(_ s: String) -> String {
        switch s.uppercased() {
        case "US$": "USD"
        case "S$": "SGD"
        case "A$": "AUD"
        case "HK$": "HKD"
        default: s.uppercased()
        }
    }

    /// Mengubah "1.250.000,50" / "1,250,000.50" / "15.000" menjadi rupiah bulat.
    public static func parseNumber(_ raw: String) -> Int64? {
        parseMinor(raw, fractionDigits: 0)
    }

    /// Seperti `parseNumber`, tapi menyimpan `fractionDigits` angka desimal (sen) dan membulatkan sisanya.
    public static func parseMinor(_ raw: String, fractionDigits: Int) -> Int64? {
        var s = raw
        while let last = s.last, last == "." || last == "," { s.removeLast() }
        guard !s.isEmpty else { return nil }

        let hasDot = s.contains(".")
        let hasComma = s.contains(",")
        var intPart = s
        var fracPart = ""

        if hasDot && hasComma {
            // Pemisah yang muncul terakhir adalah pemisah desimal.
            let lastDot = s.lastIndex(of: ".")!
            let lastComma = s.lastIndex(of: ",")!
            let decIndex = max(lastDot, lastComma)
            intPart = String(s[..<decIndex])
            fracPart = String(s[s.index(after: decIndex)...])
        } else if hasDot || hasComma {
            let sep: Character = hasDot ? "." : ","
            let parts = s.split(separator: sep, omittingEmptySubsequences: false)
            if parts.count > 2 || parts.last?.count == 3 {
                intPart = s // pemisah ribuan
            } else {
                intPart = String(parts[0])
                fracPart = String(parts[1])
            }
        }

        let digits = intPart.filter(\.isNumber)
        let frac = fracPart.filter(\.isNumber)
        guard !digits.isEmpty, var value = Int64(digits) else { return nil }
        for i in 0..<fractionDigits {
            let d = i < frac.count ? frac[frac.index(frac.startIndex, offsetBy: i)].wholeNumberValue ?? 0 : 0
            value = value * 10 + Int64(d)
        }
        if frac.count > fractionDigits,
           let next = frac[frac.index(frac.startIndex, offsetBy: fractionDigits)].wholeNumberValue, next >= 5 {
            value += 1
        }
        return value
    }
}
