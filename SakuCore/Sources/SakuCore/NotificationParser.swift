import Foundation

public enum Direction: String, Codable, Sendable, CaseIterable {
    case income, expense
}

/// Isi satu notifikasi seperti yang diteruskan Shortcuts (variabel "Notification":
/// judul, subjudul, isi, tanggal).
public struct NotificationInput: Sendable, Equatable {
    public var provider: Provider
    public var title: String?
    public var subtitle: String?
    public var body: String
    /// Tanggal notifikasi dari iOS. Nil jika automation tidak mengirimnya.
    public var postedAt: Date?

    public init(provider: Provider, title: String? = nil, subtitle: String? = nil, body: String, postedAt: Date? = nil) {
        self.provider = provider
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.postedAt = postedAt
    }

    /// Judul + subjudul + isi, dipisah baris baru. Dipakai untuk kata kunci & sidik jari.
    public var fullText: String {
        [title, subtitle, body]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Isi notifikasi dalam satu baris (untuk template yang memakai `$` = akhir teks).
    var flatBody: String {
        body.replacingOccurrences(of: "&amp;", with: "&")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// Alasan notifikasi sengaja tidak dicatat.
public enum IgnoreReason: String, Sendable, Equatable {
    case empty, otp, failed, pending, promo, informational, intermediate

    public var message: String {
        switch self {
        case .empty: "Notifikasi kosong."
        case .otp: "Berisi kode OTP/verifikasi — tidak disimpan."
        case .failed: "Transaksi gagal atau dibatalkan."
        case .pending: "Transaksi masih diproses."
        case .promo: "Notifikasi promo."
        case .informational: "Info saldo/tagihan, bukan transaksi."
        case .intermediate: "Notifikasi perantara (sisi lain sudah dicatat)."
        }
    }
}

public struct ExchangeLeg: Sendable, Equatable {
    public var currencyCode: String
    /// Satuan terkecil mata uang tsb.
    public var amount: Int64
}

public struct DayMonth: Sendable, Equatable {
    public var day: Int
    public var month: Int
}

public struct ParsedNotification: Sendable, Equatable {
    public var amount: Int64
    public var direction: Direction
    public var merchant: String?
    public var isTopUp: Bool
    /// 0...1. Di bawah ~0.6 sebaiknya masuk kotak "Perlu dicek".
    public var confidence: Double
    /// Nomor rekening tujuan / VA yang disebut (untuk mengenali transfer ke akun sendiri).
    public var counterpartyNumber: String?
    /// Nomor referensi transaksi, jika ada — pencocok duplikat terkuat.
    public var reference: String?
    /// Saldo setelah transaksi, jika notifikasi menyebutkannya.
    public var balanceAfter: Int64?
    /// Tanggal transaksi dari teks (mis. Tokopedia Card "pada 05/12"), tanpa tahun.
    public var dayMonth: DayMonth?
    /// Template yang cocok ("generic" jika tidak ada).
    public var template: String
    /// Mata uang `amount` (satuan terkecil). "IDR" untuk hampir semua notifikasi.
    public var currencyCode: String = "IDR"
    /// Sisi valas dari transaksi tukar valas (mis. "Pembelian valas USD 100,00 … Rp1.580.000").
    public var exchangeLeg: ExchangeLeg?

    public init(amount: Int64, direction: Direction, merchant: String? = nil, isTopUp: Bool = false,
                confidence: Double, counterpartyNumber: String? = nil, reference: String? = nil,
                balanceAfter: Int64? = nil, dayMonth: DayMonth? = nil, template: String = "generic") {
        self.amount = amount
        self.direction = direction
        self.merchant = merchant
        self.isTopUp = isTopUp
        self.confidence = confidence
        self.counterpartyNumber = counterpartyNumber
        self.reference = reference
        self.balanceAfter = balanceAfter
        self.dayMonth = dayMonth
        self.template = template
    }
}

/// Potongan transaksi yang datang di notifikasi terpisah.
/// Contoh nyata (dari KAYA): bayar pakai GoPay Tabungan by Jago menghasilkan
/// notifikasi GoPay berisi merchant tanpa nominal + notifikasi Jago berisi nominal tanpa merchant.
public struct PaymentFragment: Sendable, Equatable {
    public enum Part: Sendable, Equatable {
        case merchant(String)
        case amount(Int64)
    }
    public var part: Part
    public var pairKey: String

    public init(part: Part, pairKey: String) {
        self.part = part
        self.pairKey = pairKey
    }
}

public enum ParseOutcome: Sendable, Equatable {
    case transaction(ParsedNotification)
    case fragment(PaymentFragment)
    case ignored(IgnoreReason)
    case unrecognized(String)
}

public enum NotificationParser {

    // MARK: - Kata kunci

    static let incomeKeywords = [
        "dana masuk", "uang masuk", "transfer masuk", "saldo masuk", "menerima", "diterima",
        "terima uang", "kamu terima", "anda terima", "masuk ke rekening", "received", "dikreditkan",
        "kredit sebesar", "refund", "pengembalian dana", "dikembalikan", "cashback diterima",
        "isi saldo berhasil",
    ]

    static let expenseKeywords = [
        "pembayaran", "membayar", "bayar", "debit", "didebit", "transfer ke", "transfer keluar",
        "kirim uang", "mengirim", "terkirim", "pembelian", "belanja", "tarik tunai", "penarikan",
        "payment", "purchase", "paid", "spent", "spend", "qris", "transaksi berhasil", "dana keluar", "uang keluar",
    ]

    static let topUpKeywords = ["top up", "topup", "top-up", "isi saldo"]

    /// Dari KAYA (`adalahPromo_`) + tambahan.
    static let promoKeywords = [
        "promo", "diskon", "voucher", "dapatkan", "dapetin", "hanya hari ini", "jangan lewatkan",
        "jangan sampai", "cashback hingga", "s.d.", "s/d", "s&k", "gratis", "klaim", "hadiah", "bonus",
        "check-in", "check in", "checkin", "paket data", "aktifkan", "ambil coins", "beli sekarang",
    ]

    /// Jangan pernah simpan isi notifikasi ini.
    static let otpKeywords = [
        "otp", "kode verifikasi", "kode rahasia", "kode aktivasi", "kode keamanan", "kode login",
        "one time password", "one-time password", "verification code", "passcode",
        "jangan berikan kode", "jangan bagikan kode", "jangan beritahukan kode",
    ]

    static let failedKeywords = [
        "gagal", "tidak berhasil", "belum berhasil", "tidak sukses", "dibatalkan", "ditolak",
        "kedaluwarsa", "kadaluarsa", "failed", "declined",
    ]

    static let pendingKeywords = [
        "sedang diproses", "lagi memproses", "sedang memproses", "menunggu pembayaran",
        "menunggu konfirmasi", "pending", "selesaikan pembayaran", "segera bayar",
    ]

    /// Notifikasi perantara yang sisi transaksinya dicatat dari notifikasi lain (KAYA).
    static let intermediateKeywords = [
        "berhasil transfer ke tabungan by jago", "tanya jago",
    ]

    static let exchangeKeywords = [
        "valas", "kurs", "tukar", "konversi", "beli valas", "jual valas", "pembelian valas", "penjualan valas",
        "foreign exchange", "exchange",
    ]

    static let informationalKeywords = ["jatuh tempo", "tagihan kamu", "tagihanmu", "pengingat"]

    // MARK: - Parse

    /// Kompatibilitas: hanya mengembalikan transaksi lengkap.
    public static func parse(title: String?, body: String, provider: Provider) -> ParsedNotification? {
        if case let .transaction(p) = parse(NotificationInput(provider: provider, title: title, body: body)) {
            return p
        }
        return nil
    }

    public static func parse(_ input: NotificationInput) -> ParseOutcome {
        let text = input.fullText
        guard !text.isEmpty else { return .ignored(.empty) }
        let lower = text.lowercased()
        let has: ([String]) -> Bool = { list in list.contains { Categorizer.containsWord(lower, $0) } }

        // 1. Saringan keamanan & status — sebelum apa pun.
        if has(otpKeywords) { return .ignored(.otp) }
        let isRefund = has(["refund", "pengembalian dana", "dikembalikan"])
        if has(failedKeywords) && !isRefund { return .ignored(.failed) }
        if has(pendingKeywords) { return .ignored(.pending) }
        if has(intermediateKeywords) { return .ignored(.intermediate) }

        // 2. Template per aplikasi (format notifikasi asli).
        if let outcome = Templates.match(input) { return outcome }

        // 3. Parser generik berbasis kata kunci.
        return generic(input, lower: lower, has: has, isRefund: isRefund)
    }

    private static func generic(_ input: NotificationInput, lower: String,
                                has: ([String]) -> Bool, isRefund: Bool) -> ParseOutcome {
        let text = input.fullText
        let amounts = AmountParser.classifiedAmounts(in: text)
        var txAmount = amounts.first { !$0.isBalance }?.value
        var balance = amounts.first { $0.isBalance }?.value
        var currencyCode = "IDR"
        var exchangeLeg: ExchangeLeg?
        let foreign = AmountParser.foreignAmounts(in: text)
        if let fx = foreign.first(where: { !$0.isBalance }) {
            if txAmount == nil {
                // Notifikasi rekening valas: nominal dalam mata uang asing.
                txAmount = fx.minor
                currencyCode = fx.currency.code
                balance = foreign.first { $0.isBalance && $0.currency == fx.currency }?.minor
            } else if has(exchangeKeywords) {
                // Ada Rupiah DAN valas + kata tukar/kurs → transaksi tukar valas.
                exchangeLeg = ExchangeLeg(currencyCode: fx.currency.code, amount: fx.minor)
            }
        }

        let incomeScore = incomeKeywords.filter { Categorizer.containsWord(lower, $0) }.count
        let expenseScore = expenseKeywords.filter { Categorizer.containsWord(lower, $0) }.count
        let isTopUp = has(topUpKeywords)
        let isPromo = has(promoKeywords)
        let hasTxWords = incomeScore + expenseScore > 0 || isTopUp

        guard let amount = txAmount, amount > 0 else {
            if balance != nil && !hasTxWords { return .ignored(.informational) }
            if isPromo { return .ignored(.promo) }
            return .unrecognized("Nominal tidak ditemukan.")
        }
        // Promo yang menyebut nominal ("cashback hingga Rp50.000") tanpa kata transaksi.
        if isPromo && !hasTxWords { return .ignored(.promo) }
        if !hasTxWords && has(informationalKeywords) { return .ignored(.informational) }

        var direction: Direction
        var confidence: Double
        if isRefund {
            direction = .income
            confidence = 0.85
        } else if isTopUp {
            // Top up: di e-wallet saldo bertambah, di bank/PayLater saldo berkurang.
            direction = input.provider.kind == .ewallet ? .income : .expense
            confidence = 0.85
        } else if incomeScore > expenseScore {
            direction = .income
            confidence = 0.9
        } else if expenseScore > incomeScore {
            direction = .expense
            confidence = 0.9
        } else {
            direction = .expense
            confidence = 0.4
        }
        if isPromo { confidence -= 0.25 }

        var result = ParsedNotification(
            amount: amount,
            direction: direction,
            merchant: labeledParty(in: text) ?? extractMerchant(from: input.flatBody) ?? extractMerchant(from: text),
            isTopUp: isTopUp && !isRefund,
            confidence: max(0, min(1, confidence)),
            reference: reference(in: text),
            balanceAfter: balance,
            template: "generic")
        result.currencyCode = currencyCode
        if let exchangeLeg {
            result.exchangeLeg = exchangeLeg
            // "Beli/pembelian valas" = Rupiah keluar; "jual/penjualan valas" = Rupiah masuk.
            if has(["jual valas", "penjualan valas", "jual usd", "sell"]) { result.direction = .income }
            else if has(["beli valas", "pembelian valas", "beli usd", "buy"]) { result.direction = .expense }
            result.merchant = "Tukar valas \(exchangeLeg.currencyCode)"
        }
        return .transaction(result)
    }

    // MARK: - Ekstraksi

    static let merchantStopWords: Set<String> = [
        "sebesar", "senilai", "sejumlah", "pada", "berhasil", "rp", "idr", "tanggal", "tgl",
        "telah", "sudah", "dengan", "via", "menggunakan", "pake", "pakai", "untuk", "jam", "pukul",
        "on", "for", "was", "is", "has", "dari", "ke", "di", "saldo",
    ]

    static let merchantBlocklist: Set<String> = [
        "rekening", "rekeningmu", "akun", "akunmu", "saldo", "saldomu", "aplikasi", "kamu", "anda",
        "your", "you",
    ]

    /// Mengambil nama setelah "di", "ke", "kepada", "dari", "at", "to", "from".
    public static func extractMerchant(from text: String) -> String? {
        let regex = #/\b(?:di|ke|kepada|dari|at|to|from)\s+([A-Za-z0-9][A-Za-z0-9&.'\- ]{1,48})/#.ignoresCase()
        for match in text.matches(of: regex) {
            var words: [Substring] = []
            for word in match.output.1.split(separator: " ") {
                let bare = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
                if merchantStopWords.contains(bare) { break }
                if word.first?.isNumber == true && !words.isEmpty { break }
                words.append(word)
                if words.count == 5 { break }
            }
            var name = words.joined(separator: " ")
            while let last = name.last, ".,-'".contains(last) { name.removeLast() }
            name = name.trimmingCharacters(in: .whitespaces)
            guard name.count >= 2,
                  !merchantBlocklist.contains(name.lowercased()),
                  !(name.first?.isNumber ?? false)
            else { continue }
            return name
        }
        return nil
    }

    /// Format berlabel ala BCA: "Merchant: X", "Penerima: X", "Pengirim: X" (ide dari Lumi).
    static func labeledParty(in text: String) -> String? {
        guard let g = Templates.captures(
            #"(?:merchant|penerima|pengirim|tujuan)\s*:\s*([^;\n]+?)(?=\s+(?:No\.?\s*Ref|Ref(?:erensi)?|Rp|IDR)|;|\n|$)"#,
            in: text), let name = g.first?.trimmingCharacters(in: .whitespaces), name.count >= 2
        else { return nil }
        return name
    }

    /// "No. Ref: 12345678", "Ref 2026ABC123".
    static func reference(in text: String) -> String? {
        Templates.captures(#"(?:no\.?\s*ref(?:erensi)?|ref(?:erensi)?|reference)\s*[:.#]?\s*([A-Z0-9]{6,})"#, in: text)?.first
    }
}
