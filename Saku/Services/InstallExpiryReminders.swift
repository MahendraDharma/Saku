import Foundation
import SakuCore
import UserNotifications

/// Pengingat masa pasang app (profil Personal Team ±7 hari): H-2 & H-1 pukul 09.00 + 3 jam sebelum habis.
/// Identifier `app-expiry-<yyyyMMddHHmm>-<slot>`; terpisah dari pengingat cicilan (`installment-…`).
enum InstallExpiryReminders {
    /// Profil di bundle app. nil di simulator / build tanpa profil → fitur tidak aktif.
    static let profile: ProvisioningProfileInfo? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return ProvisioningProfile.parse(data)
    }()

    static var expiry: Date? { profile?.expirationDate }

    /// Dipanggil saat app dibuka & kembali aktif: buang pengingat lama (mis. dari pemasangan sebelumnya),
    /// lalu jadwalkan ulang dari profil yang sekarang terpasang.
    static func refresh() async {
        let center = UNUserNotificationCenter.current()
        let now = Date.now
        let planned = expiry.map { expiry in
            InstallExpiry.reminders(expiry: expiry, now: now).map {
                (id: InstallExpiry.identifier(expiry: expiry, slot: $0.slot), reminder: $0, expiry: expiry)
            }
        } ?? []
        let wanted = Set(planned.map(\.id))

        let stale = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(InstallExpiry.identifierPrefix) && !wanted.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }

        for item in planned {
            let content = UNMutableNotificationContent()
            content.title = "Masa pasang Saku hampir habis"
            let when = InstallExpiry.dateText(item.expiry)
            let lead = switch item.reminder.daysBefore {
            case 2: "2 hari lagi"
            case 1: "Besok"
            default: "Sekitar 3 jam lagi"
            }
            content.body = "\(lead) Saku berhenti bisa dibuka (berakhir \(when)). "
                + "Pasang ulang dari Xcode di Mac supaya tetap bisa dipakai."
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: item.reminder.fireDate)
            let request = UNNotificationRequest(
                identifier: item.id, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            // Identifier sama → menggantikan yang lama, tidak menumpuk.
            try? await center.add(request)
        }
    }
}
