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

/// Papan angka untuk nominal (layar Tambah transaksi). Mengetik digit menggeser satuan terkecil:
/// Rupiah → rupiah bulat (+ tombol "000"); valas → sen (1·2·5·0 = 12,50).
struct AmountKeypad: View {
    @Binding var minor: Int64
    var currency: Currency = .idr
    var canSave: Bool
    var onSave: () -> Void

    private static let maxMinor: Int64 = 999_999_999_999

    var body: some View {
        let zeros = currency.fractionDigits > 0 ? "00" : "000"
        VStack(spacing: 6) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", zeros, "0", "⌫"], id: \.self) { key in
                    Button { press(key) } label: {
                        Group {
                            if key == "⌫" { Image(systemName: "delete.left") } else { Text(key) }
                        }
                        .font(.system(.title2, design: .rounded).weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KeyStyle())
                    .accessibilityLabel(key == "⌫" ? "Hapus angka" : key)
                }
            }
            Button(action: onSave) { Text("Simpan").frame(maxWidth: .infinity) }
                .buttonStyle(.sakuPrimary)
                .disabled(!canSave)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color(hex: 0x0C0D11))
        .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
        .sensoryFeedback(.impact(weight: .light), trigger: minor)
    }

    private func press(_ key: String) {
        switch key {
        case "⌫": minor /= 10
        case "000", "00":
            let next = minor * (key == "000" ? 1000 : 100)
            if minor > 0, next <= Self.maxMinor { minor = next }
        default:
            guard let d = Int64(key) else { return }
            let next = minor * 10 + d
            if next <= Self.maxMinor { minor = next }
        }
    }

    private struct KeyStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
        }
    }
}
