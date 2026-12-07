import SwiftUI

/// Token desain dari Figma "Saku – UI/UX" (koleksi variabel "Saku", mode Dark).
enum Theme {
    static let bg = Color.black
    static let surface = Color(hex: 0x1C1C1E)
    static let surface2 = Color(hex: 0x2C2C2E)
    static let textSecondary = Color(hex: 0x8E8E93)
    static let accent = Color(hex: 0x5E5CE6)
    static let positive = Color(hex: 0x30D158)
    static let warning = Color(hex: 0xFF9F0A)
    static let danger = Color(hex: 0xFF453A)
    static let divider = Color(hex: 0x38383A)

    static let radiusS: CGFloat = 12
    static let radiusM: CGFloat = 18
    static let radiusL: CGFloat = 22

    /// Text style "Amount/XL" & "Amount/L" (SF Pro Rounded Bold).
    static let amountXL = Font.system(size: 36, weight: .bold, design: .rounded)
    static let amountL = Font.system(size: 30, weight: .bold, design: .rounded)
}

/// Kotak gelap bersudut membulat ("Panel" di Figma).
struct Panel<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
    }
}

struct ThemeDivider: View {
    var body: some View { Rectangle().fill(Theme.divider).frame(height: 1) }
}

/// Komponen "Stat Row": label abu-abu kiri, nilai kanan.
struct StatRow: View {
    let label: String
    let value: String
    var tint: Color?
    var body: some View {
        HStack {
            Text(label).foregroundStyle(tint ?? Theme.textSecondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(tint ?? .primary)
        }
        .font(.subheadline)
    }
}

/// Komponen "Circle Button" 40 pt.
struct CircleIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(Theme.surface, in: Circle())
    }
}

/// Komponen "FAB" 64 pt.
struct FABLabel: View {
    var systemName = "plus"
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 64, height: 64)
            .background(Theme.surface2, in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 9, y: 6)
    }
}

/// Komponen "Button": Primary (putih), Secondary (abu), Small (abu kecil).
struct SakuButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, small }
    var kind: Kind = .primary
    /// Primary yang lebih pendek (dipakai di kartu Perlu Dicek).
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(kind == .small ? .subheadline.weight(.semibold) : (compact ? .subheadline.weight(.semibold) : .headline))
            .lineLimit(1)
            .foregroundStyle(kind == .primary ? Color.black : Color.white)
            .padding(.horizontal, kind == .small ? 12 : (compact ? 16 : 20))
            .padding(.vertical, kind == .small ? 6 : (compact ? 10 : 15))
            .background(kind == .primary ? Color.white : Theme.surface2, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == SakuButtonStyle {
    static var sakuPrimary: SakuButtonStyle { SakuButtonStyle(kind: .primary) }
    static var sakuSecondary: SakuButtonStyle { SakuButtonStyle(kind: .secondary) }
    static var sakuSmall: SakuButtonStyle { SakuButtonStyle(kind: .small) }
}

/// Komponen "Bill Row": titik warna penyedia, judul, jatuh tempo, nominal.
struct BillRow: View {
    let title: String
    let dueDate: Date
    let amount: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(color).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).lineLimit(2)
                Text("\(dueDate.dueText) · \(dueDate.dayMonth)")
                    .font(.caption)
                    .foregroundStyle(dueDate.dueTint)
            }
            Spacer(minLength: 8)
            Text(amount).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}

extension Date {
    /// Merah bila terlambat, oranye bila ≤ 1 hari, selain itu abu-abu.
    var dueTint: Color {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: self)).day ?? 0
        if days < 0 { return Theme.danger }
        if days <= 1 { return Theme.warning }
        return Theme.textSecondary
    }

    /// "11 Des"
    var dayMonth: String {
        formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "id_ID")))
    }

    /// "08.12"
    var clock: String {
        formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "id_ID")))
    }

    /// "Desember 2026"
    var monthTitle: String {
        formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "id_ID")))
    }
}
