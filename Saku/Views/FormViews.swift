import SwiftUI
import SwiftData
import SakuCore

// MARK: - Tambah akun

struct AddAccountView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]

    @State private var provider: Provider = .bca
    @State private var name = ""
    @State private var balance: Int64 = 0
    @State private var limit: Int64 = 0
    @State private var dueDay = 5
    @State private var numberHints = ""
    @State private var currencyCode = "IDR"
    @State private var cardImage: Data?

    private var currency: Currency { Currency.find(currencyCode) }
    /// Valas hanya untuk rekening bank.
    private var canBeForeign: Bool { provider.kind == .bank }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Jenis", selection: $provider) {
                        ForEach(ProviderKind.allCases, id: \.self) { kind in
                            Section(kind.displayName) {
                                ForEach(Provider.allCases.filter { $0.kind == kind && $0 != .other }) {
                                    Text($0.displayName).tag($0)
                                }
                            }
                        }
                        Text("Lainnya").tag(Provider.other)
                    }
                    TextField(currency.isRupiah ? "Nama (mis. \(provider.displayName) Utama)"
                              : "Nama (mis. \(provider.displayName) Valas \(currencyCode))", text: $name)
                }
                if canBeForeign {
                    Section {
                        Picker("Mata uang", selection: $currencyCode) {
                            ForEach(Currency.all) { c in
                                Text(c.isRupiah ? "Rupiah (IDR)" : "\(c.code) — \(c.name)").tag(c.code)
                            }
                        }
                    } footer: {
                        Text("Pilih mata uang asing untuk rekening valas (mis. tabungan valas BCA/blu). Buat satu akun per mata uang.")
                    }
                }
                Section(provider.kind.isLiability ? "Utang saat ini" : "Saldo saat ini") {
                    AmountField(title: "Jumlah", minor: $balance, currency: currency)
                }
                if provider.kind.isLiability {
                    Section {
                        TextField("Limit", value: $limit, format: .number).keyboardType(.numberPad)
                        Stepper("Jatuh tempo tiap tgl \(dueDay)", value: $dueDay, in: 1...31)
                    } header: { Text("Limit & jatuh tempo") } footer: {
                        Text("Dipakai untuk menghitung sisa limit dan tanggal cicilan pertama.")
                    }
                }
                if provider.kind != .cash {
                    Section {
                        TextField("mis. 0509, 8877012345678", text: $numberHints)
                            .keyboardType(.numbersAndPunctuation)
                    } header: { Text("Nomor rekening / VA (opsional)") } footer: {
                        Text("Cukup 4 digit terakhir; pisahkan dengan koma. Dipakai mengenali transfer ke akun sendiri dan VA top up. Jangan isi PIN atau nomor kartu lengkap.")
                    }
                }
                Section {
                    CardArtPicker(imageData: $cardImage)
                } header: { Text("Tampilan kartu (opsional)") } footer: {
                    Text(CardArt.footnote)
                }
            }
            .onChange(of: provider) { if !canBeForeign { currencyCode = "IDR" } }
            .navigationTitle("Tambah Akun")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Simpan", action: save) }
            }
        }
    }

    private func save() {
        let liability = provider.kind.isLiability
        let account = Account(
            name: name.trimmingCharacters(in: .whitespaces).isEmpty
                ? (canBeForeign && currencyCode != "IDR" ? "\(provider.displayName) \(currencyCode)" : provider.displayName)
                : name,
            provider: provider,
            openingBalance: liability ? -abs(balance) : balance,
            creditLimit: liability ? limit : 0,
            dueDay: liability ? dueDay : 0,
            sortOrder: (accounts.map(\.sortOrder).max() ?? -1) + 1)
        account.currencyCode = canBeForeign ? currencyCode : "IDR"
        let hints = numberHints.trimmingCharacters(in: .whitespaces)
        account.numberHints = hints.isEmpty ? nil : hints
        account.cardImageData = cardImage
        context.insert(account)
        try? context.save()
        dismiss()
    }
}

// MARK: - Tambah transaksi

struct AddEntryView: View {
    var preselected: Account?
    var prefillAmount: Int64 = 0
    var prefillNote: String?
    var onSaved: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    @State private var account: Account?
    @State private var direction: Direction = .expense
    @State private var amount: Int64 = 0
    @State private var category: SakuCore.Category = .other
    @State private var merchant = ""
    @State private var date = Date.now
    // PayLater
    @State private var makePlan = true
    @State private var months = 1
    @State private var interest = 0.0
    @State private var firstDue = Date.now

    private var isPaylaterPurchase: Bool { account?.isLiability == true && direction == .expense }

    private var plan: [PlannedInstallment] {
        guard isPaylaterPurchase, makePlan else { return [] }
        return InstallmentPlanner.plan(principal: amount, months: months, monthlyInterestPercent: interest,
                                       firstDueDate: firstDue)
    }

    private let gridCategories: [SakuCore.Category] = [.food, .groceries, .shopping, .transport, .bills, .entertainment,
                                                       .health, .education, .topUp, .income, .debtPayment, .other]
    @FocusState private var merchantFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Jenis", selection: $direction) {
                        Text(account?.isLiability == true ? "Pembayaran" : "Masuk").tag(Direction.income)
                        Text("Keluar").tag(Direction.expense)
                    }
                    .pickerStyle(.segmented)

                    amountDisplay

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(gridCategories) { cat in categoryTile(cat) }
                    }

                    Panel(spacing: 0) {
                        HStack {
                            Text("Merchant")
                            TextField("Opsional", text: $merchant)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(Theme.textSecondary)
                                .focused($merchantFocused)
                                .submitLabel(.done)
                                .onChange(of: merchant) { autoCategory() }
                        }
                        .frame(minHeight: 44)
                        ThemeDivider()
                        DatePicker("Tanggal", selection: $date).frame(minHeight: 44)
                    }

                    if isPaylaterPurchase { paylaterPanel }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .safeAreaInset(edge: .bottom) {
                if !merchantFocused {
                    AmountKeypad(minor: $amount, currency: account?.currency ?? .idr,
                                 canSave: account != nil && amount > 0, onSave: save)
                }
            }
            .navigationTitle("Transaksi baru")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan", action: save).fontWeight(.semibold).disabled(account == nil || amount <= 0)
                }
            }
            .onAppear {
                account = account ?? preselected ?? accounts.first
                if amount == 0 { amount = prefillAmount }
                if merchant.isEmpty, let prefillNote { merchant = prefillNote }
                updateDueDate()
            }
            .onChange(of: account) { updateDueDate() }
            .onChange(of: date) { updateDueDate() }
        }
    }

    /// Nominal besar + pilihan akun di bawahnya.
    private var amountDisplay: some View {
        let currency = account?.currency ?? .idr
        return VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(currency.isRupiah ? "Rp" : currency.code)
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(currency.format(amount).trimmingPrefix(currency.isRupiah ? "Rp" : currency.code)
                        .trimmingCharacters(in: .whitespaces))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(amount == 0 ? Theme.textSecondary : .primary)
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: amount)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Nominal \(currency.format(amount))")
            Menu {
                Picker("Akun", selection: $account) {
                    ForEach(accounts) { Text($0.name).tag(Account?.some($0)) }
                }
            } label: {
                HStack(spacing: 6) {
                    if let account { Circle().fill(account.provider.color).frame(width: 10, height: 10) }
                    Text(account.map { "\(direction == .income ? "ke" : "dari") \($0.name)" } ?? "Pilih akun")
                        .font(.subheadline.weight(.semibold))
                    if let account, !account.isLiability {
                        Text("· saldo \(account.format(account.balance))")
                            .font(.subheadline).foregroundStyle(Theme.textSecondary).monospacedDigit()
                    }
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(Theme.surface, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func categoryTile(_ cat: SakuCore.Category) -> some View {
        let isOn = category == cat
        return Button { category = cat } label: {
            VStack(spacing: 6) {
                Image(systemName: cat.symbol).font(.title3).foregroundStyle(cat.tint)
                Text(cat.displayName).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, 4)
            .background(isOn ? Theme.accent.opacity(0.16) : Theme.surface,
                        in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                .strokeBorder(isOn ? Theme.accentText : Theme.border, lineWidth: isOn ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(cat.displayName)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var paylaterPanel: some View {
        Panel(spacing: 10) {
            Text("PayLater").font(.headline)
            Toggle("Buat jadwal cicilan + pengingat", isOn: $makePlan).tint(Theme.positive)
            if makePlan {
                Picker("Tenor", selection: $months) {
                    ForEach([1, 2, 3, 6, 9, 12, 24], id: \.self) { Text("\($0) bulan").tag($0) }
                }
                .pickerStyle(.menu)
                HStack {
                    Text("Bunga / bulan")
                    Spacer()
                    TextField("0", value: $interest, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 80)
                    Text("%").foregroundStyle(Theme.textSecondary)
                }
                DatePicker("Jatuh tempo pertama", selection: $firstDue, displayedComponents: .date)
                Text("Anda akan diingatkan H-3, H-1, dan pada hari jatuh tempo.")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                if !plan.isEmpty {
                    let total = plan.reduce(0) { $0 + $1.amount }
                    ThemeDivider()
                    ForEach(plan, id: \.index) { p in
                        StatRow(label: "\(p.index) · \(p.dueDate.shortDate)", value: Rupiah.format(p.amount))
                    }
                    StatRow(label: total > amount ? "Total (bunga \(Rupiah.format(total - amount)))" : "Total",
                            value: Rupiah.format(total), tint: total > amount ? Theme.warning : nil)
                }
            }
        }
    }

    private func autoCategory() {
        guard category == .other else { return }
        category = Categorizer.category(merchant: merchant, text: "", direction: direction, isTopUp: false,
                                        isLiabilityAccount: account?.isLiability ?? false)
    }

    private func updateDueDate() {
        if let account, account.dueDay > 0 {
            firstDue = InstallmentPlanner.firstDueDate(afterPurchase: date, dueDay: account.dueDay)
        }
    }

    private func save() {
        guard let account, amount > 0 else { return }
        let title = merchant.trimmingCharacters(in: .whitespaces)
        let finalCategory = direction == .income && category == .other
            ? (account.isLiability ? .debtPayment : .income) : category
        let entry = LedgerEntry(amount: amount, direction: direction, category: finalCategory,
                                merchant: title.isEmpty ? nil : title, date: date, account: account)
        context.insert(entry)
        if isPaylaterPurchase && makePlan {
            PaymentService(context: context).createPlan(
                title: title.isEmpty ? account.provider.displayName : title,
                principal: amount, months: months, monthlyInterestPercent: interest,
                firstDueDate: firstDue, account: account, purchaseDate: date, purchase: entry)
        }
        try? context.save()
        onSaved?()
        dismiss()
    }
}

// MARK: - Cicilan untuk pembelian yang sudah tercatat

struct InstallmentPlanView: View {
    let account: Account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var principal: Int64 = 0
    @State private var months = 3
    @State private var interest = 0.0
    @State private var firstDue = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nama barang / transaksi", text: $title)
                    TextField("Pokok", value: $principal, format: .number).keyboardType(.numberPad)
                    Picker("Tenor", selection: $months) {
                        ForEach([1, 2, 3, 6, 9, 12, 24], id: \.self) { Text("\($0) bulan").tag($0) }
                    }
                    HStack {
                        Text("Bunga / bulan (%)")
                        Spacer()
                        TextField("0", value: $interest, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    }
                    DatePicker("Jatuh tempo pertama", selection: $firstDue, displayedComponents: .date)
                } footer: {
                    Text("Hanya membuat jadwal & pengingat. Catat pembeliannya sebagai transaksi terpisah jika belum.")
                }
                if principal > 0 {
                    Section("Perkiraan") {
                        ForEach(InstallmentPlanner.plan(principal: principal, months: months,
                                                        monthlyInterestPercent: interest,
                                                        firstDueDate: firstDue), id: \.index) { p in
                            StatRow(label: "\(p.index). \(p.dueDate.shortDate)", value: Rupiah.format(p.amount))
                        }
                    }
                }
            }
            .navigationTitle("Cicilan \(account.provider.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        PaymentService(context: context).createPlan(
                            title: title.isEmpty ? account.provider.displayName : title,
                            principal: principal, months: months, monthlyInterestPercent: interest,
                            firstDueDate: firstDue, account: account)
                        dismiss()
                    }
                    .disabled(principal <= 0)
                }
            }
            .onAppear {
                if account.dueDay > 0 {
                    firstDue = InstallmentPlanner.firstDueDate(afterPurchase: .now, dueDay: account.dueDay)
                }
            }
        }
    }
}

// MARK: - Transfer antar akun

struct TransferView: View {
    var preselectedFrom: Account?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    @State private var from: Account?
    @State private var to: Account?
    @State private var amount: Int64 = 0
    @State private var fee: Int64 = 0

    var body: some View {
        NavigationStack {
            Form {
                Picker("Dari", selection: $from) {
                    ForEach(accounts.filter { !$0.isLiability }) { Text($0.name).tag(Account?.some($0)) }
                }
                Picker("Ke", selection: $to) {
                    ForEach(accounts.filter { $0.id != from?.id && $0.currencyCode == from?.currencyCode }) {
                        Text($0.name).tag(Account?.some($0))
                    }
                }
                AmountField(title: "Nominal", minor: $amount, currency: from?.currency ?? .idr)
                AmountField(title: "Biaya admin", minor: $fee, currency: from?.currency ?? .idr)
                if from?.isForeign == true || accounts.contains(where: \.isForeign) {
                    Text("Beda mata uang? Pakai \"Tukar Valas\".").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onChange(of: from) { if to?.currencyCode != from?.currencyCode { to = nil } }
            .navigationTitle("Transfer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        if let from, let to {
                            PaymentService(context: context).transfer(amount: amount, from: from, to: to, fee: fee)
                        }
                        dismiss()
                    }
                    .disabled(from == nil || to == nil || amount <= 0)
                }
            }
            .onAppear { from = preselectedFrom ?? accounts.first { !$0.isLiability } }
        }
    }
}

// MARK: - Tukar valas

struct ExchangeView: View {
    var preselectedTo: Account?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    @State private var from: Account?
    @State private var to: Account?
    @State private var paid: Int64 = 0
    @State private var received: Int64 = 0
    @State private var date = Date.now

    private var sources: [Account] { accounts.filter { !$0.isLiability } }

    /// Kurs tersirat (Rupiah per 1 unit valas), jika salah satu sisi Rupiah.
    private var impliedRate: (code: String, rate: Double)? {
        guard let from, let to else { return nil }
        if !from.isForeign, to.isForeign, let r = FX.impliedRate(rupiah: paid, foreignMinor: received, to.currency) {
            return (to.currencyCode, r)
        }
        if from.isForeign, !to.isForeign, let r = FX.impliedRate(rupiah: received, foreignMinor: paid, from.currency) {
            return (from.currencyCode, r)
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Dari") {
                    Picker("Akun", selection: $from) {
                        ForEach(sources) { Text("\($0.name) · \($0.format($0.balance))").tag(Account?.some($0)) }
                    }
                    AmountField(title: "Dibayar", minor: $paid, currency: from?.currency ?? .idr)
                }
                Section("Ke") {
                    Picker("Akun", selection: $to) {
                        ForEach(sources.filter { $0.currencyCode != from?.currencyCode }) {
                            Text("\($0.name) · \($0.format($0.balance))").tag(Account?.some($0))
                        }
                    }
                    AmountField(title: "Diterima", minor: $received, currency: to?.currency ?? .idr)
                }
                Section {
                    DatePicker("Tanggal", selection: $date)
                    if let impliedRate {
                        StatRow(label: "Kurs", value: "1 \(impliedRate.code) = \(RateText.format(impliedRate.rate))")
                    }
                } footer: {
                    Text("Tidak dihitung sebagai pengeluaran. Kursnya disimpan untuk menghitung nilai valas dalam Rupiah.")
                }
            }
            .navigationTitle("Tukar Valas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        if let from, let to {
                            PaymentService(context: context).exchange(paid: paid, from: from, received: received,
                                                                      to: to, date: date)
                        }
                        dismiss()
                    }
                    .disabled(from == nil || to == nil || paid <= 0 || received <= 0)
                }
            }
            .onAppear {
                to = to ?? preselectedTo ?? sources.first(where: \.isForeign)
                from = from ?? sources.first { $0.currencyCode != to?.currencyCode && !$0.isForeign }
            }
            .onChange(of: from) { if to?.currencyCode == from?.currencyCode { to = nil } }
        }
    }
}

// MARK: - Kurs

struct RatesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \ExchangeRate.code) private var rates: [ExchangeRate]
    @State private var drafts: [String: Double] = [:]

    private var codes: [String] {
        Array(Set(accounts.filter(\.isForeign).map(\.currencyCode))).sorted()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(codes, id: \.self) { code in
                        let rate = rates.first { $0.code == code }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("1 \(code) =")
                                Spacer()
                                Text("Rp")
                                TextField("0", value: Binding(
                                    get: { drafts[code] ?? rate?.rupiahPerUnit ?? 0 },
                                    set: { drafts[code] = $0 }), format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 120)
                            }
                            if let rate {
                                Text("\(rate.sourceRaw == "exchange" ? "Dari transaksi tukar" : "Diisi manual") · \(rate.updatedAt.shortDate)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Kurs dipakai untuk menampilkan nilai valas dalam Rupiah. Otomatis diperbarui setiap Anda mencatat tukar valas; bisa juga diisi manual dari kurs bank Anda.")
                }
            }
            .overlay { if codes.isEmpty { ContentUnavailableView("Belum ada rekening valas", systemImage: "dollarsign.circle") } }
            .navigationTitle("Kurs Valas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        for (code, value) in drafts { ExchangeRate.set(code, value, source: "manual", in: context) }
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }
}
