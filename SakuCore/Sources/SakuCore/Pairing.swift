import Foundation

/// Menggabungkan potongan transaksi dari dua notifikasi (pola dari KAYA, MIT):
/// GoPay "berhasil membayar transaksimu di X" (merchant) + Jago "You've paid Rp… with GoPay" (nominal).
public enum FragmentPairing {
    public static let window: TimeInterval = 120

    public struct Pending: Sendable, Equatable {
        public var fragment: PaymentFragment
        public var receivedAt: Date
        public init(fragment: PaymentFragment, receivedAt: Date) {
            self.fragment = fragment
            self.receivedAt = receivedAt
        }
    }

    public struct Paired: Sendable, Equatable {
        public var amount: Int64
        public var merchant: String
        /// Indeks potongan lama yang terpakai (hapus dari penyimpanan).
        public var consumedIndex: Int
    }

    /// Cari pasangan untuk `fragment` di antara potongan yang menunggu.
    public static func pair(_ fragment: PaymentFragment, at date: Date, with pending: [Pending]) -> Paired? {
        let candidates = pending.enumerated().filter { _, p in
            p.fragment.pairKey == fragment.pairKey
                && abs(p.receivedAt.timeIntervalSince(date)) <= window
                && !sameKind(p.fragment.part, fragment.part)
        }
        // Ambil yang waktunya paling dekat.
        guard let best = candidates.min(by: {
            abs($0.element.receivedAt.timeIntervalSince(date)) < abs($1.element.receivedAt.timeIntervalSince(date))
        }) else { return nil }
        switch (fragment.part, best.element.fragment.part) {
        case let (.amount(a), .merchant(m)), let (.merchant(m), .amount(a)):
            return Paired(amount: a, merchant: m, consumedIndex: best.offset)
        default:
            return nil
        }
    }

    static func sameKind(_ a: PaymentFragment.Part, _ b: PaymentFragment.Part) -> Bool {
        switch (a, b) {
        case (.amount, .amount), (.merchant, .merchant): true
        default: false
        }
    }
}

/// Tanggal dari teks yang hanya berisi hari/bulan (mis. Tokopedia Card "pada 05/12").
public enum DateInference {
    /// Tahun dipilih dari tanggal notifikasi; jika hasilnya > 2 hari di masa depan, pakai tahun lalu.
    public static func resolve(_ dm: DayMonth, reference: Date, calendar: Calendar = .current) -> Date? {
        let refComps = calendar.dateComponents([.year, .hour, .minute], from: reference)
        guard let year = refComps.year else { return nil }
        var comps = DateComponents(year: year, month: dm.month, day: dm.day,
                                   hour: refComps.hour, minute: refComps.minute)
        guard var date = calendar.date(from: comps) else { return nil }
        if date.timeIntervalSince(reference) > 2 * 86_400 {
            comps.year = year - 1
            date = calendar.date(from: comps) ?? date
        }
        return date
    }
}
