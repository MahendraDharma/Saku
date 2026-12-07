import Foundation
import UserNotifications

/// Pengingat jatuh tempo cicilan: H-3, H-1, dan hari H pukul 09.00.
enum BillReminders {
    static let daysBefore = [3, 1, 0]
    static let hour = 9

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
    }

    @MainActor
    static func schedule(_ installment: Installment) {
        guard !installment.isPaid else { return }
        let id = installment.id.uuidString
        let label = installment.label
        let amount = Rupiah.format(installment.amount)
        let due = installment.dueDate
        let calendar = Calendar.current

        for days in daysBefore {
            guard let day = calendar.date(byAdding: .day, value: -days, to: due),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fire > .now
            else { continue }

            let content = UNMutableNotificationContent()
            content.title = days == 0 ? "Jatuh tempo hari ini" : "Jatuh tempo \(days) hari lagi"
            content.body = "\(label) — \(amount)"
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let request = UNNotificationRequest(
                identifier: "installment-\(id)-\(days)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            UNUserNotificationCenter.current().add(request)
        }
    }

    @MainActor
    static func cancel(_ installment: Installment) {
        let id = installment.id.uuidString
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: daysBefore.map { "installment-\(id)-\($0)" })
    }
}
