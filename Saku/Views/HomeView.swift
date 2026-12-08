import SwiftUI
import SwiftData
import SakuCore

struct HomeView: View {
    /// Pindah tab (tab bar ada di RootView).
    var openTab: (RootTab) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(filter: #Predicate<Installment> { !$0.isPaid }, sort: \Installment.dueDate)
    private var openInstallments: [Installment]
    @Query(sort: \PendingCapture.receivedAt, order: .reverse) private var pending: [PendingCapture]
    @Query private var rates: [ExchangeRate]

    @State private var selected: Account?
    @State private var showAddEntry = false
    @State private var showAddAccount = false
    @State private var showTransfer = false
    @State private var showGuide = false
    @State private var showExchange = false
    @State private var showRates = false
    @State private var showReview = false
    @State private var showBills = false
    @State private var showAutomationTest = false
    @State private var addEntryFor: Account?
    @State private var message: String?
    @AppStorage("valasCollapsed") private var valasCollapsed = true

    private var assets: [Account] { accounts.filter { !$0.isLiability } }
    private var liabilities: [Account] { accounts.filter(\.isLiability) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header

                    InstallExpiryBanner()

                    if accounts.isEmpty { welcome }

                    SummaryPanel(assets: assets, liabilities: liabilities, rates: rates.table)

                    if !pending.isEmpty { reviewPanel }

                    if !accounts.isEmpty { quickActions }

                    if !openInstallments.isEmpty {
                        UpcomingBillsPanel(installments: openInstallments)
                            .onTapGesture { openTab(.bills) }
                    }

                    cards
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showReview) { ReviewInboxView() }
            .navigationDestination(isPresented: $showBills) { BillsView() }
            .navigationDestination(isPresented: $showAutomationTest) { AutomationTestView() }
            #if DEBUG
            .task { await openRequestedScreen() }
            #endif
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {}
            .sheet(item: $selected) { AccountDetailView(account: $0) }
            .sheet(isPresented: $showAddEntry) { AddEntryView() }
            .sheet(item: $addEntryFor) { AddEntryView(preselected: $0) }
            .sheet(isPresented: $showAddAccount) { AddAccountView() }
            .sheet(isPresented: $showTransfer) { TransferView() }
            .sheet(isPresented: $showGuide) { ShortcutsGuideView() }
            .sheet(isPresented: $showExchange) { ExchangeView() }
            .sheet(isPresented: $showRates) { RatesView() }
        }
    }

    /// Judul besar "Saku" + status pencatat otomatis + tambah akun.
    private var header: some View {
        HStack(spacing: 8) {
            Text("Saku").font(.largeTitle.bold())
            Spacer()
            NavigationLink { AutomationTestView() } label: { AutomationStatusChip() }
                .buttonStyle(.plain)
            Button { showAddAccount = true } label: { CircleIcon(systemName: "plus.rectangle.on.rectangle") }
                .buttonStyle(.plain)
                .accessibilityLabel("Tambah akun")
        }
        .padding(.top, 4)
    }

    // MARK: Perlu dicek — jawab langsung dari Beranda

    private var reviewPanel: some View {
        let first = pending.first { $0.kind == .review && $0.parsedAmount != nil }
        return VStack(alignment: .leading, spacing: 12) {
            Button { showReview = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full")
                    Text("\(pending.count) notifikasi perlu dicek").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("Lihat semua").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accentText)
                }
                .foregroundStyle(Theme.warning)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let item = first, let amount = item.parsedAmount {
                HStack(spacing: 12) {
                    ProviderBadge(provider: item.provider)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title ?? item.provider.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("\(item.provider.displayName) · \(item.receivedAt.reviewTime)")
                            .font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(Currency.find(item.parsedCurrencyCode ?? "IDR").format(amount))
                        .font(Theme.amountRow).monospacedDigit()
                }
                HStack(spacing: 8) {
                    Button { confirm(item, .income) } label: {
                        Label("Uang masuk", systemImage: "arrow.down").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DirectionButtonStyle(tint: Theme.positive))
                    Button { confirm(item, .expense) } label: {
                        Label("Uang keluar", systemImage: "arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DirectionButtonStyle(tint: .white))
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(colors: [Theme.warning.opacity(0.12), Theme.warning.opacity(0.02)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).strokeBorder(Theme.warning.opacity(0.35)))
    }

    private func confirm(_ item: PendingCapture, _ direction: Direction) {
        switch CaptureService(context: context).confirm(item, direction: direction) {
        case .recorded(let entry, _, _): message = "Tercatat \(entry.formatted(signed: true)). Format ini diingat."
        case .duplicate: message = "Sudah tercatat sebelumnya."
        case .ignored(let reason): message = reason.message
        case .waitingForPair: message = "Menunggu notifikasi pasangannya."
        case .needsReview(let reason): message = reason
        }
    }

    // MARK: Aksi cepat

    private var quickActions: some View {
        HStack(spacing: 8) {
            quick("Transfer", "arrow.left.arrow.right") { showTransfer = true }
                .disabled(assets.count < 2)
            quick("Tukar valas", "globe") { showExchange = true }
            quick("Kurs", "chart.line.uptrend.xyaxis") { showRates = true }
        }
    }

    private func quick(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accentText)
                Text(title).font(.footnote.weight(.medium)).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous).strokeBorder(Theme.border))
        }
        .buttonStyle(.plain)
    }

    // MARK: Kartu ala Wallet

    @ViewBuilder
    private var cards: some View {
        let table = rates.table
        let local = assets.filter { !$0.isForeign }
        let foreign = assets.filter(\.isForeign)
        if !local.isEmpty {
            groupHeader("Bank & e-wallet", Rupiah.format(local.reduce(0) { $0 + $1.balance }))
            WalletStack(accounts: local) { selected = $0 }
        }
        if !liabilities.isEmpty {
            let debt = liabilities.reduce(0) { $0 + $1.outstandingDebt }
            groupHeader("PayLater & kartu kredit", debt > 0 ? "Utang \(Rupiah.format(debt))" : "Lunas",
                        tint: debt > 0 ? Theme.warning : Theme.textSecondary)
            WalletStack(accounts: liabilities) { selected = $0 }
        }
        if !foreign.isEmpty {
            let missing = foreign.contains { table[$0.currencyCode] == nil }
            let total = foreign.compactMap { $0.rupiah($0.balance, rates: table) }.reduce(0, +)
            Button { withAnimation(.snappy) { valasCollapsed.toggle() } } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Valas").font(.title3.bold()).foregroundStyle(.primary)
                    Spacer()
                    Text(missing ? "Kurs belum lengkap" : "≈ \(Rupiah.format(total))")
                        .font(.footnote).monospacedDigit()
                        .foregroundStyle(missing ? Theme.warning : Theme.textSecondary)
                    Text(valasCollapsed ? "Buka" : "Tutup").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accentText)
                }
                .padding(.top, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if valasCollapsed {
                CardStack(accounts: foreign.sorted { $0.sortOrder < $1.sortOrder }.map { $0 }, onSelect: { _ in
                    withAnimation(.snappy) { valasCollapsed = false }
                })
                .frame(height: CardStack.peek * CGFloat(min(foreign.count, 2)), alignment: .top)
                .clipped()
            } else {
                WalletStack(accounts: foreign) { selected = $0 }
            }
        }
    }

    private func groupHeader(_ title: String, _ value: String, tint: Color = Theme.textSecondary) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.bold())
            Spacer()
            Text(value).font(.footnote).monospacedDigit().foregroundStyle(tint)
        }
        .padding(.top, 8)
    }

    #if DEBUG
    /// Lihat `DemoData.requestedScreen`. Menunggu data demo selesai diisi.
    private func openRequestedScreen() async {
        guard let screen = DemoData.requestedScreen else { return }
        for _ in 0..<40 where accounts.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
        switch screen {
        case "bank": selected = accounts.first { !$0.isLiability && !$0.isForeign }
        case "valas": selected = accounts.first(where: \.isForeign)
        case "paylater": selected = accounts.first(where: \.isLiability)
        case "review": showReview = true
        case "bills": showBills = true
        case "guide": showGuide = true
        case "automation": showAutomationTest = true
        case "add": showAddEntry = true
        case "add-paylater": addEntryFor = accounts.first(where: \.isLiability)
        case "activity": openTab(.activity)
        case "more": openTab(.more)
        default: break
        }
    }
    #endif

    private var welcome: some View {
        Panel {
            Label("Selamat datang di Saku", systemImage: "hand.wave").font(.title3.bold())
            Text("Tambahkan rekening bank, e-wallet, atau PayLater pertama Anda, lalu atur Shortcuts supaya transaksi tercatat otomatis dari notifikasi.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                Button("Tambah akun") { showAddAccount = true }.buttonStyle(.sakuPrimary)
                Button("Atur otomatis") { showGuide = true }.buttonStyle(.sakuSecondary)
            }
        }
    }
}

/// Inisial penyedia di kotak berwarna (bukan logo bank).
struct ProviderBadge: View {
    let provider: Provider
    var body: some View {
        Text(String(provider.displayName.prefix(4)))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 40, height: 40)
            .background(provider.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Tombol pilihan arah uang (Masuk / Keluar).
struct DirectionButtonStyle: ButtonStyle {
    var tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(minHeight: 44)
            .background(tint == .white ? Theme.elevated : tint.opacity(0.16), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct SummaryPanel: View {
    let assets: [Account]
    let liabilities: [Account]
    /// Kurs valas (Rupiah per unit). Valas tanpa kurs tidak ikut dijumlah.
    var rates: [String: Double] = [:]
    @AppStorage("hideBalance") private var hidden = false

    var body: some View {
        let month = Date.now
        // Semua dijumlah dalam Rupiah; valas dikonversi dengan kurs terakhir.
        let idr: (Account, Int64) -> Int64 = { account, minor in account.rupiah(minor, rates: rates) ?? 0 }
        let assetStats = assets.map { ($0, $0.stats(for: month)) }
        let remaining = assets.reduce(0) { $0 + idr($1, $1.balance) }
        let start = assetStats.reduce(0) { $0 + idr($1.0, $1.1.startBalance) }
        let moneyIn = assetStats.reduce(0) { $0 + idr($1.0, $1.1.realIncome) }
        // Belanja pakai PayLater tetap dihitung "terpakai".
        let used = (assets + liabilities).reduce(0) { $0 + idr($1, $1.stats(for: month).realSpending) }
        let debt = liabilities.reduce(0) { $0 + $1.outstandingDebt }
        let missingRates = Set(assets.filter { $0.isForeign && rates[$0.currencyCode] == nil }.map(\.currencyCode))
        let delta = remaining - start
        let ratio = moneyIn > 0 ? min(1, Double(used) / Double(moneyIn)) : (used > 0 ? 1 : 0)
        let monthName = month.formatted(.dateTime.month(.wide).locale(Locale(identifier: "id_ID")))

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Sisa uang · \(monthName)").font(.subheadline).foregroundStyle(Theme.textSecondary)
                Spacer()
                Button { hidden.toggle() } label: {
                    Image(systemName: hidden ? "eye.slash" : "eye").foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 32, alignment: .trailing)
                }
                .accessibilityLabel(hidden ? "Tampilkan saldo" : "Sembunyikan saldo")
            }
            Text(hidden ? "Rp••••••" : Rupiah.format(remaining))
                .font(Theme.amountXL)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if !hidden, delta != 0 {
                Label("\(Rupiah.format(abs(delta))) dari awal bulan", systemImage: delta > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.footnote)
                    .foregroundStyle(delta > 0 ? Theme.positive : Theme.textSecondary)
            }
            ProgressView(value: ratio)
                .tint(Theme.accentText)
                .padding(.top, 10)
                .accessibilityLabel("Terpakai \(Int(ratio * 100)) persen dari uang masuk")
            Text(moneyIn > 0 ? "Terpakai \(Int(ratio * 100))% dari uang masuk bulan ini" : "Belum ada uang masuk bulan ini")
                .font(.caption).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 10) {
                tile("Uang masuk", hidden ? "••••" : Rupiah.format(moneyIn, signed: true), tint: Theme.positive)
                tile("Terpakai", hidden ? "••••" : Rupiah.format(-used), tint: .primary)
            }
            .padding(.top, 8)
            if debt > 0 {
                StatRow(label: "Total utang PayLater", value: hidden ? "••••" : Rupiah.format(debt), tint: Theme.warning)
                    .padding(.top, 6)
            }
            if !missingRates.isEmpty {
                Text("Belum termasuk \(missingRates.sorted().joined(separator: ", ")) — atur kursnya dulu.")
                    .font(.caption).foregroundStyle(Theme.warning)
            }
        }
        .padding(20)
        .background {
            ZStack {
                Theme.surface
                RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .topTrailing, startRadius: 0, endRadius: 260)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusL, style: .continuous).strokeBorder(Theme.border))
    }

    private func tile(_ label: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(value).font(Theme.amountRow).monospacedDigit().foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
    }
}

/// Ringkasan uang di rekening valas: total per mata uang + setara Rupiah (design/valas-spec.md).
struct ValasPanel: View {
    let accounts: [Account]
    let rates: [ExchangeRate]
    let onExchange: () -> Void
    let onRates: () -> Void
    @AppStorage("hideBalance") private var hidden = false

    var body: some View {
        let groups = Dictionary(grouping: accounts, by: \.currencyCode).sorted { $0.key < $1.key }
        let table = rates.table
        let totalIDR = accounts.compactMap { $0.rupiah($0.balance, rates: table) }.reduce(0, +)
        Panel {
            HStack {
                Text("Valas").font(.headline)
                Spacer()
                Text(hidden ? "≈ Rp••••" : "≈ \(Rupiah.format(totalIDR))")
                    .font(.subheadline).monospacedDigit().foregroundStyle(Theme.textSecondary)
            }
            ForEach(groups, id: \.key) { code, items in
                ThemeDivider()
                row(code: code, items: items)
            }
            HStack(spacing: 8) {
                Button(action: onExchange) {
                    Label("Tukar valas", systemImage: "dollarsign.arrow.circlepath").frame(maxWidth: .infinity)
                }
                Button(action: onRates) {
                    Label("Atur kurs", systemImage: "chart.line.uptrend.xyaxis").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.sakuSmall)
            .padding(.top, 4)
        }
    }

    private func row(code: String, items: [Account]) -> some View {
        let currency = Currency.find(code)
        let total = items.reduce(0) { $0 + $1.balance }
        let rate = rates.first { $0.code == code }
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hidden ? "\(code) ••••" : currency.format(total))
                    .font(.title3.bold()).monospacedDigit()
                Text(items.map(\.name).joined(separator: ", "))
                    .font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                if let rate {
                    Text(hidden ? "≈ Rp••••"
                         : "≈ \(Rupiah.format(FX.toRupiah(total, currency, rate: rate.rupiahPerUnit)))")
                        .font(.subheadline).monospacedDigit()
                    Text("Kurs \(RateText.format(rate.rupiahPerUnit)) · \(rate.updatedAt.shortDate)")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                } else {
                    Text("Kurs belum diatur").font(.subheadline).foregroundStyle(Theme.warning)
                    Text("Tidak ikut dijumlah").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }
}

/// Kurs bisa pecahan (JPY Rp105,50) — tampilkan maksimal 2 desimal.
enum RateText {
    static func format(_ rate: Double) -> String {
        "Rp" + rate.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "id_ID")))
    }
}

struct UpcomingBillsPanel: View {
    let installments: [Installment]

    var body: some View {
        let soon = installments.filter { $0.dueDate < Calendar.current.date(byAdding: .day, value: 30, to: .now)! }
        Panel {
            HStack {
                Text("Tagihan 30 hari ke depan").font(.headline)
                Spacer()
                Text(Rupiah.format(soon.reduce(0) { $0 + $1.amount }))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            if soon.isEmpty {
                Text("Tidak ada tagihan dalam 30 hari.").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            ForEach(soon.prefix(4)) { item in
                BillRow(title: [item.account?.name, item.label].compactMap { $0 }.joined(separator: " · "),
                        dueDate: item.dueDate, amount: Rupiah.format(item.amount),
                        color: item.account?.provider.color ?? .gray)
            }
        }
    }
}
