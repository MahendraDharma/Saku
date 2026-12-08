import Foundation

/// Isi penting `embedded.mobileprovision` di bundle app. Saku dipasang dari Xcode dengan Personal Team
/// gratis → profil biasanya hanya berlaku 7 hari; setelah itu app tidak bisa dibuka sampai dipasang ulang.
public struct ProvisioningProfileInfo: Equatable, Sendable {
    public var expirationDate: Date
    public var creationDate: Date?
    public var name: String?
    public var teamName: String?

    public init(expirationDate: Date, creationDate: Date? = nil, name: String? = nil, teamName: String? = nil) {
        self.expirationDate = expirationDate
        self.creationDate = creationDate
        self.name = name
        self.teamName = teamName
    }
}

public enum ProvisioningProfile {
    /// Profil = plist XML yang dibungkus tanda tangan CMS (biner). Cari potongan `<?xml … </plist>` lalu baca
    /// dengan PropertyListSerialization. Mengembalikan nil bila bukan profil / tanpa `ExpirationDate`.
    /// Sertifikat & daftar perangkat di dalamnya sengaja tidak dibaca.
    public static func parse(_ data: Data) -> ProvisioningProfileInfo? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.upperBound..<data.endIndex)
        else { return nil }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any],
              let expiration = plist["ExpirationDate"] as? Date
        else { return nil }
        return ProvisioningProfileInfo(
            expirationDate: expiration,
            creationDate: plist["CreationDate"] as? Date,
            name: plist["Name"] as? String,
            teamName: plist["TeamName"] as? String)
    }
}

/// Pengingat & tingkat peringatan menjelang profil kedaluwarsa.
public enum InstallExpiry {
    public enum Urgency: Equatable, Sendable {
        /// Masih lebih dari 2 hari — tidak perlu ditampilkan.
        case none
        /// ≤ 2 hari lagi.
        case soon
        /// ≤ 6 jam lagi.
        case critical
        /// Sudah lewat.
        case expired
    }

    public static let soonWindow: TimeInterval = 2 * 24 * 3600
    public static let criticalWindow: TimeInterval = 6 * 3600

    public static func urgency(expiry: Date, now: Date) -> Urgency {
        let left = expiry.timeIntervalSince(now)
        if left <= 0 { return .expired }
        if left <= criticalWindow { return .critical }
        if left <= soonWindow { return .soon }
        return .none
    }

    public struct Reminder: Equatable, Sendable {
        /// "h2", "h1", atau "3h".
        public var slot: String
        public var fireDate: Date
        /// 2 / 1 untuk H-2 / H-1; nil untuk pengingat 3 jam sebelum habis.
        public var daysBefore: Int?
    }

    public static let identifierPrefix = "app-expiry-"
    public static let reminderHour = 9
    public static let finalLead: TimeInterval = 3 * 3600

    /// H-2 & H-1 pukul 09.00 waktu lokal (hari kalender tanggal habis), plus 3 jam sebelum habis.
    /// Yang sudah lewat atau tidak sebelum waktu habis dilewati. Paling banyak 3 (batas 64 notifikasi iOS).
    public static func reminders(expiry: Date, now: Date, calendar: Calendar = .current) -> [Reminder] {
        var result: [Reminder] = []
        for days in [2, 1] {
            guard let day = calendar.date(byAdding: .day, value: -days, to: expiry),
                  let fire = calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: day)
            else { continue }
            result.append(Reminder(slot: "h\(days)", fireDate: fire, daysBefore: days))
        }
        result.append(Reminder(slot: "3h", fireDate: expiry.addingTimeInterval(-finalLead), daysBefore: nil))
        return result
            .filter { $0.fireDate > now && $0.fireDate < expiry }
            .sorted { $0.fireDate < $1.fireDate }
    }

    /// `app-expiry-<yyyyMMddHHmm UTC>-<slot>` — ikut berubah saat app dipasang ulang (profil baru).
    public static func identifier(expiry: Date, slot: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmm"
        return "\(identifierPrefix)\(f.string(from: expiry))-\(slot)"
    }

    /// "Senin, 14 Des 2026 pukul 10.30".
    public static func dateText(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = "EEEE, d MMM yyyy 'pukul' HH.mm"
        return f.string(from: date)
    }

    /// Sisa waktu singkat: "2 hari 3 jam", "5 jam 10 menit", "12 menit", "sudah habis".
    public static func remainingText(expiry: Date, now: Date) -> String {
        let total = Int(expiry.timeIntervalSince(now))
        guard total > 0 else { return "sudah habis" }
        let days = total / 86_400, hours = (total % 86_400) / 3600, minutes = (total % 3600) / 60
        if days > 0 { return hours > 0 ? "\(days) hari \(hours) jam" : "\(days) hari" }
        if hours > 0 { return minutes > 0 ? "\(hours) jam \(minutes) menit" : "\(hours) jam" }
        return "\(max(minutes, 1)) menit"
    }

}
