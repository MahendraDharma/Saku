import SwiftUI
import SakuCore

/// Kartu peringatan di Home saat masa pasang ≤ 2 hari (merah saat ≤ 6 jam). Tidak tampil tanpa profil.
struct InstallExpiryBanner: View {
    var expiry: Date? = InstallExpiryReminders.expiry

    var body: some View {
        if let expiry {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let urgency = InstallExpiry.urgency(expiry: expiry, now: context.date)
                if urgency != .none {
                    card(expiry: expiry, now: context.date, urgency: urgency)
                }
            }
        }
    }

    private func card(expiry: Date, now: Date, urgency: InstallExpiry.Urgency) -> some View {
        let tint = urgency == .soon ? Theme.warning : Theme.danger
        let headline = switch urgency {
        case .expired: "Masa pasang Saku sudah habis"
        case .critical: "Masa pasang tinggal \(InstallExpiry.remainingText(expiry: expiry, now: now))"
        default: "Masa pasang Saku hampir habis"
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: urgency == .soon ? "clock.badge.exclamationmark" : "exclamationmark.octagon.fill")
                Text(headline).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(tint)
            Text("Masa pasang berakhir \(InstallExpiry.dateText(expiry))")
                .font(.subheadline)
            Text("Sambungkan iPhone ke Mac → buka proyek Saku di Xcode → tekan Run (▶). Data di iPhone tetap aman.")
                .font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
