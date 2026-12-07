import SwiftUI
import SakuCore

/// Kartu bertumpuk seperti di Wallet: tiap kartu (kecuali terakhir) hanya terlihat 64 pt bagian atasnya.
/// Ketuk untuk membuka detail.
struct CardStack: View {
    let accounts: [Account]
    let onSelect: (Account) -> Void
    static let peek: CGFloat = 64

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(accounts.enumerated()), id: \.element.id) { index, account in
                let isLast = index == accounts.count - 1
                AccountCard(account: account)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: isLast ? nil : Self.peek, alignment: .top)
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(account) }
            }
        }
    }
}

/// Kartu berbentuk kartu asli (85,6 × 54 mm). Bila pengguna memilih gambar kartunya, gambar itu yang tampil
/// (seperti Worthful); kalau tidak, tampilan standar berwarna penyedia tanpa logo bank.
struct AccountCard: View {
    let account: Account

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous)
        // Kotak berasio kartu menentukan ukuran; isi (gambar / tampilan standar) mengikuti kotak itu.
        Color.clear
            .frame(maxWidth: .infinity)
            .aspectRatio(CardArt.aspectRatio, contentMode: .fit)
            .overlay {
                if let art = CardArt.image(for: account) {
                    Image(uiImage: art)
                        .resizable()
                        .scaledToFill()
                        .overlay(alignment: .topTrailing) { balanceChip.padding(14) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(account.name), \(balanceText)")
                } else {
                    standard
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 6, y: -2)
            .contentShape(shape)
    }

    private var standard: some View {
        let color = account.provider.color
        return VStack(alignment: .leading) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.provider.displayName).font(.title3.weight(.semibold))
                    Text(kindText).font(.caption).opacity(0.8)
                }
                Spacer()
                balanceChip
            }
            Spacer()
            HStack(alignment: .lastTextBaseline) {
                Text(account.name).font(.headline).lineLimit(1)
                Spacer()
                if account.isLiability, account.dueDay > 0 {
                    Text("Jatuh tempo tgl \(account.dueDay)").font(.caption).opacity(0.85)
                }
            }
        }
        .padding(20)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [color, color.mix(with: .black, by: 0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.08)).frame(width: 260, height: 260).offset(x: 200, y: -110)
                Circle().fill(.white.opacity(0.05)).frame(width: 180, height: 180).offset(x: -60, y: 120)
            }
        }
    }

    private var balanceChip: some View {
        Text(balanceText)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.black.opacity(0.55), in: Capsule())
    }

    private var kindText: String {
        if account.isForeign { return "Valas · \(account.currencyCode)" }
        if account.isLiability, account.creditLimit > 0 {
            return "\(account.kind.displayName) · limit \(Rupiah.format(account.creditLimit))"
        }
        return account.kind.displayName
    }

    private var balanceText: String {
        account.isLiability ? "Utang \(account.format(account.outstandingDebt))" : account.format(account.balance)
    }
}

/// Komponen "Entry Row": ikon kategori 40 pt, judul, "Kategori · 08.12" + ⚡︎ bila dari notifikasi.
struct EntryRow: View {
    let entry: LedgerEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.category.symbol)
                .font(.system(size: 17))
                .frame(width: 40, height: 40)
                .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.subheadline).lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(entry.category.displayName) · \(entry.date.clock)")
                        .foregroundStyle(Theme.textSecondary)
                    if entry.source == .notification {
                        Image(systemName: "bolt.fill").foregroundStyle(Theme.accent)
                            .accessibilityLabel("Tercatat otomatis")
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(entry.formatted(signed: true))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(entry.direction == .income ? Theme.positive : .primary)
        }
    }
}
