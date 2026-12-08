import SwiftUI
import SwiftData
import SakuCore

struct HomeView: View {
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

    private var assets: [Account] { accounts.filter { !$0.isLiability } }
    private var liabilities: [Account] { accounts.filter(\.isLiability) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header

                    InstallExpiryBanner()

                    if accounts.isEmpty { welcome }

                    SummaryPanel(assets: assets, liabilities: liabilities, rates: rates.table)

                    if assets.contains(where: \.isForeign) {
                        ValasPanel(accounts: assets.filter(\.isForeign), rates: rates,
                                   onExchange: { showExchange = true }, onRates: { showRates = true })
                    }

                    if !pending.isEmpty {
                        NavigationLink { ReviewInboxView() } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "tray.full")
                                Text("\(pending.count) notifikasi perlu dicek").font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                            }
                            .foregroundStyle(Theme.warning)
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .background(Theme.warning.opacity(0.16),
                                        in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    if !openInstallments.isEmpty {
                        UpcomingBillsPanel(installments: openInstallments)
                    }

                    if assets.count > 1 {
                        Button { showTransfer = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "arrow.left.arrow.right")
                                Text("Transfer antar akun")
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    CardStack(accounts: assets) { selected = $0 }
                        .padding(.top, 4)

                    if !liabilities.isEmpty {
                        Text("PayLater & Kartu Kredit")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        CardStack(accounts: liabilities) { selected = $0 }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 120)
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                Button { showAddEntry = true } label: { FABLabel() }
                    .buttonStyle(.plain)
                    .disabled(accounts.isEmpty)
                    .accessibilityLabel("Tambah transaksi")
                    .padding(.bottom, 20)
            }
            .navigationDestination(isPresented: $showReview) { ReviewInboxView() }
            .navigationDestination(isPresented: $showBills) { BillsView() }
            .navigationDestination(isPresented: $showAutomationTest) { AutomationTestView() }
            #if DEBUG
            .task { await openRequestedScreen() }
            #endif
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

    /// Judul besar "Saku" + tombol bulat Tagihan & menu (pengganti navigation bar).
    private var header: some View {
        HStack(spacing: 8) {
            Text("Saku").font(.largeTitle.bold())
            NavigationLink { AutomationTestView() } label: { AutomationStatusChip() }
                .buttonStyle(.plain)
            Spacer()
            NavigationLink { BillsView() } label: { CircleIcon(systemName: "calendar") }
                .accessibilityLabel("Semua tagihan")
            Menu {
                Button("Tambah akun", systemImage: "creditcard") { showAddAccount = true }
                Button("Tukar valas", systemImage: "dollarsign.arrow.circlepath") { showExchange = true }
                Button("Kurs valas", systemImage: "chart.line.uptrend.xyaxis") { showRates = true }
                Button("Atur pencatat otomatis", systemImage: "bolt.badge.automatic") { showGuide = true }
                Button("Uji automation", systemImage: "checkmark.seal") { showAutomationTest = true }
            } label: { CircleIcon(systemName: "ellipsis") }
                .accessibilityLabel("Menu")
        }
        .padding(.top, 4)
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
        default: break
        }
    }
    #endif

    private var welcome: some View {
        Panel {
            Text("Selamat datang 👋").font(.title3.bold())
            Text("Tambahkan rekening bank, e-wallet, atau PayLater pertama Anda, lalu atur Shortcuts supaya transaksi tercatat otomatis dari notifikasi.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Button("Tambah akun") { showAddAccount = true }
                .buttonStyle(.sakuPrimary)
        }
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

        Panel {
            HStack {
                Text("Sisa uang bulan ini").font(.subheadline).foregroundStyle(Theme.textSecondary)
                Spacer()
                Button { hidden.toggle() } label: {
                    Image(systemName: hidden ? "eye.slash" : "eye").foregroundStyle(Theme.textSecondary)
                }
                .accessibilityLabel(hidden ? "Tampilkan saldo" : "Sembunyikan saldo")
            }
            Text(hidden ? "Rp••••••" : Rupiah.format(remaining))
                .font(Theme.amountXL)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            ThemeDivider()
            StatRow(label: "Awal bulan", value: hidden ? "••••" : Rupiah.format(start))
            StatRow(label: "Uang masuk", value: hidden ? "••••" : Rupiah.format(moneyIn))
            StatRow(label: "Terpakai", value: hidden ? "••••" : Rupiah.format(used))
            if debt > 0 {
                StatRow(label: "Total utang PayLater", value: hidden ? "••••" : Rupiah.format(debt),
                        tint: Theme.warning)
            }
            if !missingRates.isEmpty {
                Text("Belum termasuk \(missingRates.sorted().joined(separator: ", ")) — atur kursnya dulu.")
                    .font(.caption).foregroundStyle(Theme.warning)
            }
        }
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
