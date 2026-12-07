import Foundation

/// Sidik jari stabil (FNV-1a 64-bit) supaya notifikasi yang sama tidak tercatat dua kali,
/// misalnya saat automation berjalan ulang. `Hasher` tidak dipakai karena hasilnya
/// berubah setiap aplikasi dijalankan.
///
/// Penting: dua pembelian identik (mis. dua kali beli kopi Rp18.000 di tempat sama)
/// menghasilkan teks yang sama persis. Karena itu tanggal notifikasi ikut di-hash:
/// - teks sama + tanggal sama  → notifikasi yang sama terkirim dua kali → duplikat pasti
/// - teks sama + tanggal beda  → bisa jadi transaksi kedua → lihat `DuplicatePolicy`
public enum Fingerprint {
    public static func make(provider: Provider, text: String, postedAt: Date? = nil) -> String {
        let normalized = text.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        var key = "\(provider.rawValue)|\(normalized)"
        if let postedAt { key += "|\(Int64(postedAt.timeIntervalSince1970.rounded()))" }
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

/// Keputusan untuk notifikasi yang teksnya sama dengan yang sudah tercatat.
public enum DuplicatePolicy {
    public enum Verdict: Equatable, Sendable {
        /// Belum pernah ada → catat.
        case new
        /// Notifikasi yang sama persis (teks + tanggal) → abaikan.
        case exactDuplicate
        /// Teks sama, waktu berdekatan → masuk "Perlu dicek" sebagai kemungkinan duplikat.
        case possibleDuplicate
    }

    /// Jendela "kemungkinan duplikat" untuk teks identik dengan tanggal berbeda.
    public static let nearWindow: TimeInterval = 90

    /// - Parameters:
    ///   - exactFingerprint: sidik jari teks + tanggal notifikasi.
    ///   - textFingerprint: sidik jari teks saja.
    ///   - existing: entri yang sudah ada (sidik jari teks+tanggal, sidik jari teks, waktu).
    public static func verdict(exactFingerprint: String, textFingerprint: String, at date: Date,
                               hasPostedDate: Bool,
                               existing: [(exact: String?, text: String?, date: Date)]) -> Verdict {
        if existing.contains(where: { $0.exact == exactFingerprint }) {
            return .exactDuplicate
        }
        let sameText = existing.filter { $0.text == textFingerprint }
        guard !sameText.isEmpty else { return .new }
        // Tanpa tanggal notifikasi kita tidak bisa membedakan kiriman ulang dari transaksi kedua.
        if !hasPostedDate { return .possibleDuplicate }
        if sameText.contains(where: { abs($0.date.timeIntervalSince(date)) <= nearWindow }) {
            return .possibleDuplicate
        }
        return .new
    }
}
