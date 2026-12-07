import Foundation

/// Jenis akun. PayLater & kartu kredit adalah kewajiban (utang), bukan aset.
public enum ProviderKind: String, Codable, Sendable, CaseIterable {
    case bank, ewallet, paylater, creditCard, cash

    public var isLiability: Bool { self == .paylater || self == .creditCard }

    public var displayName: String {
        switch self {
        case .bank: "Bank"
        case .ewallet: "E-Wallet"
        case .paylater: "PayLater"
        case .creditCard: "Kartu Kredit"
        case .cash: "Tunai"
        }
    }
}

/// Bank, e-wallet, dan PayLater yang didukung.
public enum Provider: String, Codable, Sendable, CaseIterable, Identifiable {
    // Bank
    case bca, mandiri, bri, bni, blu, jago, seabank, jenius
    // E-wallet
    case gopay, ovo, dana, shopeepay, linkaja
    // PayLater
    case gopayLater, shopeePayLater, kredivo, akulaku
    // Lainnya
    case creditCard, cash, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bca: "BCA"
        case .mandiri: "Mandiri"
        case .bri: "BRI"
        case .bni: "BNI"
        case .blu: "blu"
        case .jago: "Bank Jago"
        case .seabank: "SeaBank"
        case .jenius: "Jenius"
        case .gopay: "GoPay"
        case .ovo: "OVO"
        case .dana: "DANA"
        case .shopeepay: "ShopeePay"
        case .linkaja: "LinkAja"
        case .gopayLater: "GoPay Later"
        case .shopeePayLater: "SPayLater"
        case .kredivo: "Kredivo"
        case .akulaku: "Akulaku"
        case .creditCard: "Kartu Kredit"
        case .cash: "Tunai"
        case .other: "Lainnya"
        }
    }

    public var kind: ProviderKind {
        switch self {
        case .bca, .mandiri, .bri, .bni, .blu, .jago, .seabank, .jenius: .bank
        case .gopay, .ovo, .dana, .shopeepay, .linkaja: .ewallet
        case .gopayLater, .shopeePayLater, .kredivo, .akulaku: .paylater
        case .creditCard: .creditCard
        case .cash: .cash
        case .other: .bank
        }
    }

    /// Warna dasar kartu (RGB hex). Desain kartu dibuat generik, bukan salinan kartu asli.
    public var colorHex: UInt32 {
        switch self {
        case .bca: 0x0060AF
        case .mandiri: 0x003D79
        case .bri: 0x00529C
        case .bni: 0xE0561F
        case .blu: 0x17A9BD
        case .jago: 0xE8961A
        case .seabank: 0xE8650A
        case .jenius: 0x0096CC
        case .gopay: 0x00A3C8
        case .ovo: 0x4C2A86
        case .dana: 0x118EEA
        case .shopeepay: 0xE2492B
        case .linkaja: 0xD71F26
        case .gopayLater: 0x00805A
        case .shopeePayLater: 0xB5121B
        case .kredivo: 0x1E5BB8
        case .akulaku: 0xC8202A
        case .creditCard: 0x3A3A3C
        case .cash: 0x2E7D32
        case .other: 0x5E5CE6
        }
    }

    /// Kata kunci untuk mengenali penyedia ini disebut di teks notifikasi lain
    /// (misalnya notifikasi BCA "Pembayaran tagihan Kredivo").
    public var mentionKeywords: [String] {
        switch self {
        case .gopayLater: ["gopaylater", "gopay later", "paylater gopay"]
        case .shopeePayLater: ["spaylater", "shopee paylater", "shopeepay later"]
        case .kredivo: ["kredivo"]
        case .akulaku: ["akulaku"]
        case .gopay: ["gopay"]
        case .ovo: ["ovo"]
        case .dana: ["dana"]
        case .shopeepay: ["shopeepay"]
        case .linkaja: ["linkaja"]
        default: [displayName.lowercased()]
        }
    }
}
