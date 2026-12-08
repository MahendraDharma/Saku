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

/// Tumpukan kartu ala Apple Wallet yang urutannya bisa ditukar (design/redesign/MASTER.md):
/// - ketuk kartu di belakang → naik ke depan; ketuk kartu depan → buka detail;
/// - tahan sebentar kartu depan lalu geser ke bawah → pindah ke belakang, ke atas → kartu paling belakang maju.
///   (Tahan dulu supaya geser biasa tetap menggulir halaman.)
/// Urutan disimpan ke `sortOrder`, jadi kartu depan tetap di depan saat app dibuka lagi.
struct WalletStack: View {
    let accounts: [Account]
    let onSelect: (Account) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGFloat = 0
    @State private var holding = false
    @State private var cardHeight: CGFloat = 220
    private let peek = CardStack.peek
    private let threshold: CGFloat = 50

    var body: some View {
        let ordered = accounts.sorted { $0.sortOrder < $1.sortOrder }
        ZStack(alignment: .top) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, account in
                let isFront = index == ordered.count - 1
                AccountCard(account: account)
                    .background(GeometryReader { g in
                        Color.clear.onAppear { if isFront { cardHeight = g.size.height } }
                    })
                    .scaleEffect(isFront && holding ? 1.02 : 1)
                    .shadow(color: .black.opacity(isFront && holding ? 0.5 : 0), radius: 18, y: 10)
                    .offset(y: CGFloat(index) * peek + (isFront ? drag : 0))
                    .zIndex(Double(index))
                    .onTapGesture { isFront ? onSelect(account) : bringToFront(account, in: ordered) }
                    .gesture(isFront ? swapGesture(ordered) : nil)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(isFront ? "Buka detail" : "Jadikan kartu depan")
                    .accessibilityAction(named: "Jadikan kartu depan") { bringToFront(account, in: ordered) }
            }
        }
        .frame(height: CGFloat(max(0, ordered.count - 1)) * peek + cardHeight, alignment: .top)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.82), value: ordered.map(\.id))
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: drag)
        .sensoryFeedback(.selection, trigger: ordered.map(\.id))
    }

    private func swapGesture(_ ordered: [Account]) -> some Gesture {
        LongPressGesture(minimumDuration: 0.25)
            .onEnded { _ in holding = true }
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($drag) { value, state, _ in
                if case .second(true, let d?) = value { state = min(160, max(-100, d.translation.height * 0.8)) }
            }
            .onEnded { value in
                holding = false
                guard case .second(true, let d?) = value else { return }
                if d.translation.height > threshold { frontToBack(ordered) }
                else if d.translation.height < -threshold { backToFront(ordered) }
            }
    }

    private func bringToFront(_ account: Account, in ordered: [Account]) {
        save(ordered.filter { $0.id != account.id } + [account], original: ordered)
    }
    private func frontToBack(_ ordered: [Account]) {
        guard let front = ordered.last, ordered.count > 1 else { return }
        save([front] + ordered.dropLast(), original: ordered)
    }
    private func backToFront(_ ordered: [Account]) {
        guard let back = ordered.first, ordered.count > 1 else { return }
        save(Array(ordered.dropFirst()) + [back], original: ordered)
    }

    /// Pakai ulang nilai sortOrder milik grup ini saja, supaya urutan grup lain tidak berubah.
    private func save(_ newOrder: [Account], original: [Account]) {
        var slots = original.map(\.sortOrder).sorted()
        if Set(slots).count != slots.count { let base = slots.first ?? 0; slots = Array(base..<(base + slots.count)) }
        for (account, slot) in zip(newOrder, slots) { account.sortOrder = slot }
        try? context.save()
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
    /// Tampilkan nama akun (layar Aktivitas, semua akun) alih-alih nama kategori.
    var showAccount = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.category.symbol)
                .font(.body)
                .foregroundStyle(entry.category.tint)
                .frame(width: 40, height: 40)
                .background(Theme.surface2, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(showAccount ? (entry.account?.name ?? "—") : entry.category.displayName) · \(entry.date.clock)")
                        .foregroundStyle(Theme.textSecondary)
                    if entry.source == .notification {
                        Image(systemName: "bolt.fill").foregroundStyle(Theme.accentText)
                            .accessibilityLabel("Tercatat otomatis")
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(entry.formatted(signed: true))
                .font(Theme.amountRow)
                .monospacedDigit()
                .foregroundStyle(entry.direction == .income ? Theme.positive : .primary)
        }
    }
}
