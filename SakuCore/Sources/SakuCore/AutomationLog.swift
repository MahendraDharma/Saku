import Foundation

/// Satu kali automation Shortcuts memanggil "Catat dari Notifikasi".
/// Hanya ringkasan hasil yang disimpan — TIDAK pernah teks notifikasi (bisa berisi OTP).
public struct AutomationRun: Codable, Equatable, Sendable, Identifiable {
    public enum Result: String, Codable, Sendable {
        case recorded, duplicate, ignored, waiting, review

        /// Automation-nya sendiri berhasil jalan; ini hanya soal isi notifikasinya.
        public var title: String {
            switch self {
            case .recorded: "Tercatat"
            case .duplicate: "Sudah tercatat sebelumnya"
            case .ignored: "Diabaikan"
            case .waiting: "Menunggu notifikasi pasangannya"
            case .review: "Masuk Perlu Dicek"
            }
        }
    }

    public var id: UUID
    public var provider: Provider
    public var date: Date
    public var result: Result
    /// Mis. "Keluar Rp200.360 · Transfer keluar" atau "Notifikasi promo."
    public var summary: String

    public init(id: UUID = UUID(), provider: Provider, date: Date, result: Result, summary: String) {
        self.id = id
        self.provider = provider
        self.date = date
        self.result = result
        self.summary = summary
    }
}

/// Status automation per sumber, dihitung dari riwayat jalan.
public enum AutomationHealth: Equatable, Sendable {
    /// Belum pernah jalan sejak riwayat dicatat.
    case never
    /// Jalan dalam `AutomationLog.quietAfterDays` hari terakhir.
    case active(lastRun: Date)
    /// Pernah jalan, tapi sudah lama tidak — mungkin automation mati, atau memang belum ada transaksi.
    case quiet(lastRun: Date)

    public var lastRun: Date? {
        switch self {
        case .never: nil
        case .active(let d), .quiet(let d): d
        }
    }
}

/// Riwayat ringkas (cincin, maksimal `limit` entri, terbaru di depan).
public struct AutomationLog: Codable, Equatable, Sendable {
    public static let limit = 50
    public static let quietAfterDays = 7

    public private(set) var runs: [AutomationRun]

    public init(runs: [AutomationRun] = []) {
        self.runs = Array(runs.sorted { $0.date > $1.date }.prefix(Self.limit))
    }

    public mutating func append(_ run: AutomationRun) {
        runs.insert(run, at: 0)
        runs.sort { $0.date > $1.date }
        if runs.count > Self.limit { runs.removeLast(runs.count - Self.limit) }
    }

    public func lastRun(for provider: Provider? = nil) -> AutomationRun? {
        runs.first { provider == nil || $0.provider == provider }
    }

    /// Jalan pertama setelah `date` (dipakai mode "Tes langsung").
    public func firstRun(after date: Date, provider: Provider? = nil) -> AutomationRun? {
        runs.last { $0.date > date && (provider == nil || $0.provider == provider) }
    }

    public func health(for provider: Provider? = nil, now: Date = .now, calendar: Calendar = .current) -> AutomationHealth {
        guard let last = lastRun(for: provider) else { return .never }
        let limit = calendar.date(byAdding: .day, value: -Self.quietAfterDays, to: now) ?? now
        return last.date >= limit ? .active(lastRun: last.date) : .quiet(lastRun: last.date)
    }

    /// Sumber yang pernah menjalankan automation, terbaru dulu.
    public var providers: [Provider] {
        var seen: [Provider] = []
        for run in runs where !seen.contains(run.provider) { seen.append(run.provider) }
        return seen
    }

    // MARK: Simpan sebagai JSON (UserDefaults)

    public static func decode(_ data: Data?) -> AutomationLog {
        guard let data, let log = try? JSONDecoder().decode(AutomationLog.self, from: data) else { return AutomationLog() }
        return log
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
}
