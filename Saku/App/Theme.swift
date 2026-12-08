import SwiftUI
import SakuCore

/// Token desain v2 (`design/redesign/MASTER.md`, disusun dengan skill ui-ux-pro-max). Mode gelap OLED.
/// Nama token lama tetap dipakai supaya seluruh layar ikut berubah; jangan hardcode warna di view.
enum Theme {
    static let bg = Color.black
    static let surface = Color(hex: 0x121318)
    static let surface2 = Color(hex: 0x1C1E26)
    static let elevated = Color(hex: 0x262935)
    static let border = Color.white.opacity(0.08)
    /// Kontras 7,6:1 di atas `surface` (lama #8E8E93).
    static let textSecondary = Color(hex: 0xA3A8B5)
    /// Isi tombol utama / tab aktif (teks putih di atasnya 4,6:1).
    static let accent = Color(hex: 0x6D6AF0)
    /// Teks & ikon ungu di latar gelap.
    static let accentText = Color(hex: 0x9B99FF)
    /// Uang masuk.
    static let positive = Color(hex: 0x34D399)
    static let warning = Color(hex: 0xFBBF24)
    static let danger = Color(hex: 0xF87171)
    static let divider = Color.white.opacity(0.08)
    /// Warna kategori di grafik (selalu disertai label).
    static let chart: [Color] = [Color(hex: 0x60A5FA), Color(hex: 0xA78BFA), Color(hex: 0xF472B6), Color(hex: 0xFBBF24),
                                 Color(hex: 0x2DD4BF), Color(hex: 0xFB923C)]

    static let radiusS: CGFloat = 12
    static let radiusM: CGFloat = 16
    static let radiusL: CGFloat = 24

    /// Nominal (SF Pro Rounded) — ikut Dynamic Type.
    static let amountXL = Font.system(.largeTitle, design: .rounded).bold()
    static let amountL = Font.system(.title, design: .rounded).bold()
    static let amountRow = Font.system(.body, design: .rounded).weight(.semibold)
}

extension SakuCore.Category {
    /// Warna ikon kategori (selalu bersama ikon + nama).
    var tint: Color {
        switch self {
        case .food: Theme.chart[1]
        case .groceries, .shopping: Theme.chart[0]
        case .transport: Theme.chart[2]
        case .bills: Theme.chart[3]
        case .entertainment, .education: Theme.chart[4]
        case .health: Theme.danger
        case .income: Theme.positive
        case .topUp, .transfer, .exchange, .debtPayment: Theme.accentText
        case .other: Theme.textSecondary
        }
    }
}

/// Kotak gelap bersudut membulat ("Panel" di Figma).
struct Panel<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).strokeBorder(Theme.border))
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

/// Tombol bulat 44 pt (target sentuh minimum iOS).
struct CircleIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Theme.surface, in: Circle())
            .overlay(Circle().strokeBorder(Theme.border))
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
            .foregroundStyle(Color.white)
            .padding(.horizontal, kind == .small ? 14 : (compact ? 16 : 20))
            .padding(.vertical, kind == .small ? 8 : (compact ? 11 : 15))
            .frame(minHeight: kind == .small ? 36 : 44)
            .background(kind == .primary ? Theme.accent : Theme.surface2, in: Capsule())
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
