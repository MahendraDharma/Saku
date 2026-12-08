import SwiftUI
import SwiftData

/// Tab utama v2 (design/redesign/MASTER.md): Beranda · Aktivitas · ＋ · Tagihan · Lainnya.
enum RootTab: Hashable {
    case home, activity, bills, more
}

struct RootView: View {
    @State private var tab: RootTab = .home
    @State private var showAdd = false
    @Query private var accounts: [Account]

    var body: some View {
        TabView(selection: $tab) {
            HomeView(openTab: { tab = $0 })
                .tabBarSpace()
                .tag(RootTab.home)
            NavigationStack { ActivityView() }
                .tabBarSpace()
                .tag(RootTab.activity)
            NavigationStack { BillsView() }
                .tabBarSpace()
                .tag(RootTab.bills)
            NavigationStack { MoreView() }
                .tabBarSpace()
                .tag(RootTab.more)
        }
        .toolbar(.hidden, for: .tabBar)
        .overlay(alignment: .bottom) {
            SakuTabBar(tab: $tab, canAdd: !accounts.isEmpty) { showAdd = true }
        }
        .sheet(isPresented: $showAdd) { AddEntryView() }
    }
}

private extension View {
    /// Ruang kosong di bawah konten supaya item terakhir tidak tertutup tab bar melayang.
    func tabBarSpace() -> some View {
        toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: SakuTabBar.height) }
    }
}

/// Tab bar melayang (kaca) dengan tombol tambah di tengah.
struct SakuTabBar: View {
    static let height: CGFloat = 72
    @Binding var tab: RootTab
    var canAdd: Bool
    var onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Beranda", "house")
            item(.activity, "Aktivitas", "list.bullet")
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(Theme.accent, in: Circle())
                    .shadow(color: Theme.accent.opacity(0.5), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .disabled(!canAdd)
            .opacity(canAdd ? 1 : 0.4)
            .accessibilityLabel("Tambah transaksi")
            item(.bills, "Tagihan", "calendar")
            item(.more, "Lainnya", "square.grid.2x2")
        }
        .frame(height: SakuTabBar.height)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.1)))
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: tab)
    }

    private func item(_ value: RootTab, _ title: String, _ symbol: String) -> some View {
        Button { tab = value } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(.title3)).frame(height: 26)
                Text(title).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(tab == value ? Theme.accentText : Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == value ? .isSelected : [])
    }
}
