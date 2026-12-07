import Foundation

public enum Category: String, Codable, Sendable, CaseIterable, Identifiable {
    case food, groceries, transport, shopping, bills, entertainment, health, education
    case topUp, transfer, exchange, debtPayment, income, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .food: "Makan & Minum"
        case .groceries: "Kebutuhan Harian"
        case .transport: "Transportasi"
        case .shopping: "Belanja Online"
        case .bills: "Tagihan & Pulsa"
        case .entertainment: "Hiburan"
        case .health: "Kesehatan"
        case .education: "Pendidikan"
        case .topUp: "Top Up"
        case .transfer: "Transfer"
        case .exchange: "Tukar Valas"
        case .debtPayment: "Bayar Cicilan"
        case .income: "Pemasukan"
        case .other: "Lainnya"
        }
    }

    /// Nama SF Symbol.
    public var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .groceries: "basket"
        case .transport: "car"
        case .shopping: "bag"
        case .bills: "bolt"
        case .entertainment: "play.tv"
        case .health: "cross.case"
        case .education: "book"
        case .topUp: "arrow.up.circle"
        case .transfer: "arrow.left.arrow.right"
        case .exchange: "dollarsign.arrow.circlepath"
        case .debtPayment: "calendar.badge.checkmark"
        case .income: "arrow.down.circle"
        case .other: "square.grid.2x2"
        }
    }
}

/// Menebak kategori dari nama merchant & teks notifikasi.
public enum Categorizer {

    /// Urutan penting: aturan pertama yang cocok yang dipakai.
    static let rules: [(Category, [String])] = [
        (.debtPayment, ["tagihan paylater", "bayar tagihan", "pembayaran tagihan", "cicilan", "angsuran",
                        "spaylater", "gopaylater", "gopay later", "kredivo", "akulaku"]),
        (.food, ["gofood", "grabfood", "shopeefood", "starbucks", "kfc", "mcdonald", "mcd", "janji jiwa",
                 "kopi kenangan", "fore", "chatime", "warung", "resto", "restoran", "cafe", "kafe",
                 "bakmi", "solaria", "hokben", "pizza", "burger", "kopi"]),
        (.groceries, ["indomaret", "alfamart", "alfamidi", "superindo", "hypermart", "transmart",
                      "lotte mart", "ranch market", "farmers market", "lawson", "familymart"]),
        (.transport, ["gojek", "goride", "gocar", "grab", "grabbike", "grabcar", "maxim", "bluebird",
                      "krl", "mrt", "lrt", "transjakarta", "kai", "pertamina", "shell", "spbu",
                      "parkir", "tol", "e-toll", "flazz"]),
        (.shopping, ["tokopedia", "shopee", "lazada", "blibli", "tiktok shop", "zalora", "uniqlo", "ikea"]),
        (.bills, ["pln", "token listrik", "listrik", "pdam", "bpjs", "telkom", "indihome", "pulsa",
                  "paket data", "telkomsel", "indosat", "smartfren", "first media", "biznet", "myrepublic"]),
        (.entertainment, ["netflix", "spotify", "youtube", "disney", "vidio", "cgv", "xxi", "cinepolis",
                          "steam", "playstation", "apple.com"]),
        (.health, ["apotek", "kimia farma", "guardian", "century", "halodoc", "alodokter", "klinik",
                   "rumah sakit", "siloam", "mayapada"]),
        (.education, ["udemy", "coursera", "ruangguru", "zenius", "sekolah", "kampus", "ukt", "spp"]),
        // Terakhir, supaya nama toko yang lebih spesifik menang.
        (.transfer, ["transfer keluar", "account transfer"]),
    ]

    /// `isLiabilityAccount`: notifikasi berasal dari akun PayLater/kartu kredit itu sendiri,
    /// jadi menyebut "Kredivo" di sana berarti belanja, bukan bayar cicilan.
    public static func category(
        merchant: String?,
        text: String,
        direction: Direction,
        isTopUp: Bool,
        isLiabilityAccount: Bool = false
    ) -> Category {
        if isTopUp { return .topUp }
        let haystack = ((merchant ?? "") + " " + text).lowercased()
        if direction == .income { return .income }
        for (category, keywords) in rules
        where !(isLiabilityAccount && category == .debtPayment)
            && keywords.contains(where: { containsWord(haystack, $0) }) {
            return category
        }
        return .other
    }

    /// Cocok hanya jika kata kunci berdiri sendiri ("tri" tidak cocok dengan "listrik").
    static func containsWord(_ text: String, _ keyword: String) -> Bool {
        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: keyword, range: searchRange) {
            let beforeOK = range.lowerBound == text.startIndex
                || !text[text.index(before: range.lowerBound)].isLetter
            let afterOK = range.upperBound == text.endIndex || !text[range.upperBound].isLetter
            if beforeOK && afterOK { return true }
            searchRange = range.upperBound..<text.endIndex
        }
        return false
    }
}
