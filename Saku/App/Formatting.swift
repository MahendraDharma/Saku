import SwiftUI
import SakuCore

enum Rupiah {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.maximumFractionDigits = 0
        return f
    }()

    /// 1250000 → "Rp1.250.000". `signed` menambahkan + / −.
    static func format(_ value: Int64, signed: Bool = false) -> String {
        let number = formatter.string(from: NSNumber(value: abs(value))) ?? "\(abs(value))"
        let sign = value < 0 ? "−" : (signed && value > 0 ? "+" : "")
        return "\(sign)Rp\(number)"
    }
}

/// Kolom nominal dalam satuan terkecil mata uang: Rupiah bulat, valas boleh desimal (12,50).
/// Label di kiri, nilai rata kanan dengan awalan "Rp"/kode mata uang; kosong (bukan "0") saat belum diisi.
struct AmountField: View {
    let title: String
    @Binding var minor: Int64
    var currency: Currency = .idr
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(currency.isRupiah ? "Rp" : currency.code).foregroundStyle(.secondary)
            TextField("0", value: Binding<Double?>(
                get: { minor == 0 ? nil : currency.majorValue(minor) },
                set: { minor = $0.map(currency.minorUnits(fromMajor:)) ?? 0 }),
                // Locale perangkat (bukan id_ID paksa) supaya pemisah desimal sama dengan tombol keypad.
                format: .number.precision(.fractionLength(0...currency.fractionDigits)))
                .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .fixedSize()
                .focused($focused)
        }
        // Seluruh baris bisa diketuk, bukan hanya angka kecil di kanan.
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

/// Nominal besar di tengah (Figma "Amount/XL") — dipakai di layar Tambah Transaksi.
struct BigAmountField: View {
    @Binding var minor: Int64
    var currency: Currency = .idr
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text("Nominal").font(.footnote).foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(currency.isRupiah ? "Rp" : currency.code)
                    .foregroundStyle(minor == 0 ? Theme.textSecondary : .primary)
                TextField("0", value: Binding<Double?>(
                    get: { minor == 0 ? nil : currency.majorValue(minor) },
                    set: { minor = $0.map(currency.minorUnits(fromMajor:)) ?? 0 }),
                    format: .number.precision(.fractionLength(0...currency.fractionDigits)))
                    .keyboardType(currency.fractionDigits > 0 ? .decimalPad : .numberPad)
                    .fixedSize()
                    .focused($focused)
            }
            .font(Theme.amountXL)
            .monospacedDigit()
            .minimumScaleFactor(0.5)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nominal")
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Provider {
    var color: Color { Color(hex: colorHex) }
}

extension Date {
    /// "Hari ini", "Kemarin", atau "Senin, 7 Des".
    var dayTitle: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Hari ini" }
        if cal.isDateInYesterday(self) { return "Kemarin" }
        return formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Locale(identifier: "id_ID")))
    }

    var shortDate: String {
        formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "id_ID")))
    }

    /// "3 hari lagi", "Hari ini", "Terlambat 2 hari".
    var dueText: String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: self)).day ?? 0
        switch days {
        case 0: return "Hari ini"
        case 1: return "Besok"
        case 2...: return "\(days) hari lagi"
        default: return "Terlambat \(-days) hari"
        }
    }
}
