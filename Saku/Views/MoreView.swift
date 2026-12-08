import SwiftUI
import SwiftData

/// Tab "Lainnya": isi menu ⋯ lama + valas, pencatat otomatis, dan Perlu dicek.
struct MoreView: View {
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var rates: [ExchangeRate]
    @Query private var pending: [PendingCapture]
    @State private var showAddAccount = false
    @State private var showExchange = false
    @State private var showRates = false
    @State private var showGuide = false

    var body: some View {
        let foreign = accounts.filter { !$0.isLiability && $0.isForeign }
        List {
            if !foreign.isEmpty {
                Section {
                    ValasPanel(accounts: foreign, rates: rates,
                               onExchange: { showExchange = true }, onRates: { showRates = true })
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            Section("Akun & valas") {
                row("Tambah akun", "creditcard", Theme.accentText) { showAddAccount = true }
                row("Tukar valas", "dollarsign.arrow.circlepath", Theme.chart[0]) { showExchange = true }
                row("Kurs valas", "chart.line.uptrend.xyaxis", Theme.chart[4]) { showRates = true }
            }
            Section("Pencatat otomatis") {
                NavigationLink { AutomationTestView() } label: {
                    HStack {
                        icon("checkmark.seal", Theme.positive)
                        Text("Uji automation")
                        Spacer()
                        AutomationStatusChip()
                    }
                }
                row("Atur pencatat otomatis", "bolt.badge.automatic", Theme.warning) { showGuide = true }
                NavigationLink { ReviewInboxView() } label: {
                    HStack {
                        icon("tray.full", Theme.warning)
                        Text("Perlu dicek")
                        Spacer()
                        if !pending.isEmpty {
                            Text("\(pending.count)")
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(Theme.warning)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Lainnya")
        .sheet(isPresented: $showAddAccount) { AddAccountView() }
        .sheet(isPresented: $showExchange) { ExchangeView() }
        .sheet(isPresented: $showRates) { RatesView() }
        .sheet(isPresented: $showGuide) { ShortcutsGuideView() }
    }

    private func icon(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.body)
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }

    private func row(_ title: String, _ symbol: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                icon(symbol, tint)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
