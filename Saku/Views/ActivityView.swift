import SwiftUI
import SwiftData
import SakuCore

/// Tab "Aktivitas": semua transaksi dari semua akun, per hari, dengan cari + filter akun
/// dan bar pengeluaran per kategori bulan ini (design/redesign/MASTER.md).
struct ActivityView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var rates: [ExchangeRate]
    @State private var search = ""
    @State private var accountID: UUID?
    @State private var selected: Account?

    private static let pageLimit = 400

    var body: some View {
        let table = rates.table
        let filtered = entries.filter { entry in
            (accountID == nil || entry.account?.id == accountID) && matches(entry)
        }
        let shown = Array(filtered.prefix(Self.pageLimit))
        let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                chips
                if search.isEmpty {
                    CategoryBars(entries: filtered, rates: table)
                }
                if days.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "Belum ada transaksi" : "Tidak ditemukan",
                                           systemImage: search.isEmpty ? "list.bullet" : "magnifyingglass")
                        .padding(.top, 30)
                }
                ForEach(days, id: \.key) { day, items in
                    let net = items.compactMap { $0.account?.rupiah($0.signedAmount, rates: table) }
                        .reduce(0, +)
                    HStack {
                        Text(day.dayTitle.uppercased())
                        Spacer()
                        Text(Rupiah.format(net, signed: true))
                            .foregroundStyle(net > 0 ? Theme.positive : Theme.textSecondary)
                            .monospacedDigit()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 8)
                    .padding(.horizontal, 4)
                    Panel(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { ThemeDivider().padding(.leading, 52) }
                            Button { selected = entry.account } label: {
                                EntryRow(entry: entry, showAccount: accountID == nil)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if filtered.count > Self.pageLimit {
                    Text("Menampilkan \(Self.pageLimit) transaksi terbaru. Pakai cari atau filter akun untuk yang lebih lama.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .navigationTitle("Aktivitas")
        .searchable(text: $search, prompt: "Cari merchant atau catatan")
        .sheet(item: $selected) { AccountDetailView(account: $0) }
    }

    private func matches(_ entry: LedgerEntry) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return [entry.merchant, entry.note, entry.category.displayName, entry.account?.name]
            .compactMap { $0 }
            .contains { $0.localizedCaseInsensitiveContains(q) }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Semua akun", isOn: accountID == nil) { accountID = nil }
                ForEach(accounts) { account in
                    chip(account.name, isOn: accountID == account.id, dot: account.provider.color) {
                        accountID = accountID == account.id ? nil : account.id
                    }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(_ title: String, isOn: Bool, dot: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot { Circle().fill(dot).frame(width: 8, height: 8) }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isOn ? Color.black : .primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isOn ? Color.white : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? .clear : Theme.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Bar horizontal pengeluaran per kategori bulan ini, diurutkan terbesar (skill: chart "Compare Categories").
/// Transfer antar akun sendiri tidak dihitung; valas tanpa kurs dilewati.
struct CategoryBars: View {
    let entries: [LedgerEntry]
    let rates: [String: Double]
    var limit = 5

    var body: some View {
        let start = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
        let spent = entries.filter { $0.date >= start && $0.direction == .expense && !$0.isInternalMovement }
        let totals = Dictionary(grouping: spent, by: \.category)
            .map { cat, items in (cat, items.compactMap { $0.account?.rupiah($0.amount, rates: rates) }.reduce(0, +)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        if let top = totals.first?.1 {
            Panel(spacing: 10) {
                HStack {
                    Text("Terpakai per kategori").font(.headline)
                    Spacer()
                    Text(Date.now.formatted(.dateTime.month(.wide).locale(Locale(identifier: "id_ID"))))
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(totals.prefix(limit), id: \.0) { cat, value in
                    HStack(spacing: 10) {
                        Label(cat.displayName, systemImage: cat.symbol)
                            .labelStyle(.titleOnly)
                            .font(.footnote)
                            .lineLimit(1)
                            .frame(width: 96, alignment: .leading)
                        GeometryReader { g in
                            Capsule().fill(Theme.surface2)
                                .overlay(alignment: .leading) {
                                    Capsule().fill(cat.tint)
                                        .frame(width: max(6, g.size.width * CGFloat(value) / CGFloat(top)))
                                }
                        }
                        .frame(height: 10)
                        Text(Rupiah.format(value))
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .frame(minWidth: 84, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(cat.displayName), \(Rupiah.format(value))")
                }
            }
        }
    }
}
