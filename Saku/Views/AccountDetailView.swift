import SwiftUI
import SwiftData
import SakuCore

struct AccountDetailView: View {
    @Bindable var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var rates: [ExchangeRate]

    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var showAddEntry = false
    @State private var showPlan = false
    @State private var showTransfer = false
    @State private var paying: Installment?
    @State private var confirmDelete = false
    @State private var showCardArt = false

    private var openInstallments: [Installment] {
        (account.installments ?? []).filter { !$0.isPaid }.sorted { $0.dueDate < $1.dueDate }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    topBar
                    AccountCard(account: account)
                    balancePanel
                    if account.isLiability { installmentsPanel }
                    entriesList
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 120)
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) { bottomActions }
            .sheet(isPresented: $showAddEntry) { AddEntryView(preselected: account) }
            .sheet(isPresented: $showPlan) { InstallmentPlanView(account: account) }
            .sheet(isPresented: $showTransfer) { TransferView(preselectedFrom: account) }
            .sheet(item: $paying) { PayInstallmentView(installment: $0) }
            .sheet(isPresented: $showCardArt) { CardArtSheet(account: account) }
            .confirmationDialog("Hapus \(account.name) beserta semua transaksinya?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Hapus", role: .destructive) {
                    (account.installments ?? []).forEach { BillReminders.cancel($0) }
                    context.delete(account)
                    try? context.save()
                    dismiss()
                }
            }
        }
    }

    // MARK: Top bar — kembali, pil bulan, menu

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: { CircleIcon(systemName: "chevron.left") }
                .accessibilityLabel("Kembali")
            Menu {
                Picker("Bulan", selection: $month) {
                    ForEach(recentMonths, id: \.self) { Text($0.monthTitle).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(month.monthTitle).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.surface, in: Capsule())
            }
            Spacer()
            Menu {
                Button("Tambah transaksi", systemImage: "plus") { showAddEntry = true }
                if account.isLiability {
                    Button("Tambah cicilan", systemImage: "calendar.badge.plus") { showPlan = true }
                }
                Button("Tampilan kartu", systemImage: "photo.on.rectangle") { showCardArt = true }
                Button("Hapus akun", systemImage: "trash", role: .destructive) { confirmDelete = true }
            } label: { CircleIcon(systemName: "ellipsis") }
                .accessibilityLabel("Menu")
        }
        .padding(.top, 8)
    }

    /// Awal bulan ini dan 11 bulan sebelumnya (tag Picker harus sama persis dengan `month`).
    private var recentMonths: [Date] {
        let cal = Calendar.current
        let current = cal.dateInterval(of: .month, for: .now)?.start ?? .now
        return (0..<12).compactMap { cal.date(byAdding: .month, value: -$0, to: current) }
    }

    // MARK: Saldo / utang

    private var balancePanel: some View {
        let stats = account.stats(for: month)
        return Panel {
            Text(account.isLiability ? "Utang belum dibayar" : "Saldo")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
            Text(account.format(account.isLiability ? account.outstandingDebt : account.balance))
                .font(Theme.amountL)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if account.isLiability, account.creditLimit > 0 {
                let ratio = min(1, Double(account.outstandingDebt) / Double(account.creditLimit))
                ProgressBar(value: ratio, height: 8, tint: Theme.warning)
                HStack {
                    Text("\(Int((ratio * 100).rounded()))% limit terpakai")
                    Spacer()
                    Text("Sisa \(Rupiah.format(account.availableLimit ?? 0))").monospacedDigit()
                }
                .font(.caption).foregroundStyle(Theme.textSecondary)
            } else if !account.isLiability, stats.startBalance > 0 {
                let ratio = min(1, Double(stats.used) / Double(stats.startBalance))
                ProgressBar(value: ratio, height: 6, tint: .white)
                Text("Terpakai \(ratio.formatted(.percent.precision(.fractionLength(0...1)).locale(Locale(identifier: "id_ID")))) dari saldo awal bulan")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if account.isForeign {
                let rate = rates.first { $0.code == account.currencyCode }
                StatRow(label: "Setara Rupiah",
                        value: account.rupiah(account.balance, rates: rates.table).map { "≈ \(Rupiah.format($0))" }
                            ?? "Kurs belum diatur")
                if let rate {
                    StatRow(label: "Kurs 1 \(account.currencyCode)",
                            value: "\(RateText.format(rate.rupiahPerUnit)) · \(rate.updatedAt.shortDate)")
                }
            }
            ThemeDivider()
            if account.isLiability {
                if account.creditLimit > 0 { StatRow(label: "Limit", value: Rupiah.format(account.creditLimit)) }
                StatRow(label: "Belanja bulan ini", value: account.format(stats.used))
                StatRow(label: "Dibayar bulan ini", value: account.format(stats.moneyIn))
            } else {
                StatRow(label: "Awal bulan", value: account.format(stats.startBalance))
                StatRow(label: "Uang masuk", value: account.format(stats.moneyIn))
                StatRow(label: "Terpakai bulan ini", value: account.format(stats.used))
            }
        }
    }

    // MARK: Cicilan (PayLater)

    private var installmentsPanel: some View {
        let open = openInstallments
        return Panel(spacing: 14) {
            HStack {
                Text("Cicilan belum lunas").font(.headline)
                Spacer()
                Button { showPlan = true } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .accessibilityLabel("Tambah cicilan")
            }
            if open.isEmpty {
                Text("Tidak ada cicilan aktif.").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            ForEach(Array(open.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 12) {
                    BillRow(title: item.label, dueDate: item.dueDate, amount: Rupiah.format(item.amount),
                            color: account.provider.color)
                    Button("Bayar") { paying = item }.buttonStyle(.sakuSmall)
                }
                if index < open.count - 1 { ThemeDivider() }
            }
            if !open.isEmpty {
                Text("Pengingat aktif: H-3, H-1, dan hari H pukul \(String(format: "%02d.00", BillReminders.hour))")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: Transaksi per hari

    private var entriesList: some View {
        let cal = Calendar.current
        let inMonth = (account.entries ?? [])
            .filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) }
            .sorted { $0.date > $1.date }
        let days = Dictionary(grouping: inMonth) { cal.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }

        return VStack(alignment: .leading, spacing: 18) {
            if inMonth.isEmpty {
                Text("Belum ada transaksi bulan ini.")
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
            }
            ForEach(days, id: \.key) { day, entries in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(day.dayTitle).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(account.format(entries.reduce(0) { $0 + $1.signedAmount }, signed: true))
                            .font(.subheadline).foregroundStyle(Theme.textSecondary).monospacedDigit()
                    }
                    ForEach(entries) { entry in
                        EntryRow(entry: entry)
                            .contextMenu {
                                if let raw = entry.rawText {
                                    Text(raw)
                                }
                                Button("Hapus", systemImage: "trash", role: .destructive) {
                                    PaymentService(context: context).delete(entry)
                                }
                            }
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    // MARK: Tombol bawah — aksi utama + FAB

    private var bottomActions: some View {
        HStack(spacing: 12) {
            if account.isLiability {
                if let next = openInstallments.first {
                    Button { paying = next } label: {
                        Text("Bayar tagihan \(Rupiah.format(next.amount))").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.sakuPrimary)
                } else {
                    Spacer()
                }
            } else {
                Button { showTransfer = true } label: {
                    Label("Transfer", systemImage: "arrow.right").frame(maxWidth: .infinity)
                }
                .buttonStyle(.sakuPrimary)
            }
            Button { showAddEntry = true } label: { FABLabel() }
                .buttonStyle(.plain)
                .accessibilityLabel("Tambah transaksi")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}

/// Bilah kemajuan tipis (limit terpakai / saldo terpakai).
struct ProgressBar: View {
    let value: Double
    var height: CGFloat = 6
    var tint: Color = .white
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface2)
                Capsule().fill(tint).frame(width: max(height, geo.size.width * value))
            }
        }
        .frame(height: height)
    }
}

/// Pilih dari akun mana cicilan dibayar.
struct PayInstallmentView: View {
    let installment: Installment
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @State private var source: Account?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StatRow(label: installment.label, value: Rupiah.format(installment.amount))
                    StatRow(label: "Jatuh tempo", value: installment.dueDate.shortDate)
                }
                Section("Dibayar dari") {
                    Picker("Akun", selection: $source) {
                        Text("Tidak dicatat (hanya tandai lunas)").tag(Account?.none)
                        ForEach(accounts.filter { !$0.isLiability && !$0.isForeign }) { a in
                            Text("\(a.name) · \(a.format(a.balance))").tag(Account?.some(a))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("Bayar Cicilan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tandai Lunas") {
                        PaymentService(context: context).markPaid(installment, from: source)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Ganti / hapus gambar kartu untuk akun yang sudah ada.
struct CardArtSheet: View {
    @Bindable var account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CardArtPicker(imageData: $account.cardImageData)
                } footer: { Text(CardArt.footnote) }
            }
            .navigationTitle("Tampilan Kartu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Selesai") { try? context.save(); dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
