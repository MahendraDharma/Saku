import SwiftUI
import SwiftData
import SakuCore

/// Notifikasi yang belum bisa dicatat otomatis.
struct ReviewInboxView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PendingCapture.receivedAt, order: .reverse) private var pending: [PendingCapture]
    @State private var manual: PendingCapture?
    @State private var message: String?
    /// Pilihan Masuk/Keluar & "Ingat format ini" per notifikasi.
    @State private var choice: [UUID: Direction] = [:]
    @State private var forget: Set<UUID> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Notifikasi yang belum bisa dicatat otomatis. Tidak ada yang hilang — periksa lalu catat dengan satu ketukan.")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
                if pending.isEmpty {
                    ContentUnavailableView("Semua beres", systemImage: "checkmark.circle")
                        .padding(.top, 40)
                }
                ForEach(pending) { item in card(item) }
                if pending.contains(where: { $0.kind == .review }) {
                    Text("Tip: setelah menambah akun yang dibutuhkan, ketuk “Coba lagi” — Saku akan membaca ulang notifikasinya.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(Theme.bg)
        .navigationTitle("Perlu dicek")
        .navigationBarTitleDisplayMode(.large)
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {}
        .sheet(item: $manual) { item in
            AddEntryView(
                preselected: (try? context.fetch(FetchDescriptor<Account>()))?.first { $0.provider == item.provider },
                prefillAmount: item.parsedAmount ?? AmountParser.firstAmount(in: item.fullText) ?? 0,
                prefillNote: item.parsedMerchant ?? NotificationParser.extractMerchant(from: item.body),
                onSaved: { context.delete(item); try? context.save() })
        }
    }

    private func card(_ item: PendingCapture) -> some View {
        Panel(spacing: 10) {
            HStack(spacing: 8) {
                ProviderBadge(provider: item.provider)
                if item.kind == .possibleDuplicate {
                    Text("Kemungkinan duplikat").font(.caption.weight(.semibold)).foregroundStyle(Theme.warning)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Theme.warning.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                Text(item.receivedAt.reviewTime).font(.caption).foregroundStyle(Theme.textSecondary)
                Spacer()
                if let amount = item.parsedAmount {
                    Text(Currency.find(item.parsedCurrencyCode ?? "IDR").format(amount))
                        .font(Theme.amountRow).monospacedDigit()
                }
                Button { context.delete(item); try? context.save() } label: {
                    Image(systemName: "trash").font(.subheadline).foregroundStyle(Theme.textSecondary)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Hapus notifikasi")
            }
            VStack(alignment: .leading, spacing: 2) {
                if let title = item.title, !title.isEmpty { Text(title).font(.subheadline.weight(.semibold)) }
                if let subtitle = item.subtitle, !subtitle.isEmpty { Text(subtitle).font(.subheadline) }
                Text(item.body).font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
            Label(item.reason, systemImage: "bell")
                .font(.footnote).foregroundStyle(Theme.warning)
            actions(for: item)
        }
    }

    @ViewBuilder
    private func actions(for item: PendingCapture) -> some View {
        let hasAmount = item.parsedAmount != nil || AmountParser.firstAmount(in: item.fullText) != nil
        switch item.kind {
        case .possibleDuplicate:
            HStack(spacing: 8) {
                Button("Catat (transaksi kedua)") { confirm(item, item.parsedDirection) }
                    .buttonStyle(SakuButtonStyle(kind: .primary, compact: true))
                Button("Duplikat, hapus", role: .destructive) { context.delete(item); try? context.save() }
                    .buttonStyle(.sakuSmall)
            }
        case .review, .fragment:
            VStack(alignment: .leading, spacing: 10) {
                if hasAmount {
                    let selected = choice[item.id] ?? item.parsedDirection
                    Text("Ini uang…").font(.subheadline.weight(.semibold))
                    HStack(spacing: 10) {
                        directionTile(item, .income, "Masuk", "Menambah saldo", "arrow.down", selected)
                        directionTile(item, .expense, "Keluar", "Mengurangi saldo", "arrow.up", selected)
                    }
                    if item.kind == .review {
                        Toggle(isOn: Binding(get: { !forget.contains(item.id) },
                                             set: { if $0 { forget.remove(item.id) } else { forget.insert(item.id) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Ingat format ini", systemImage: "brain").font(.subheadline.weight(.semibold))
                                Text("Notifikasi serupa dicatat otomatis tanpa ditanya lagi")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .tint(Theme.positive)
                    }
                    Button { confirm(item, selected, remember: !forget.contains(item.id)) } label: {
                        Label("Simpan", systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.sakuPrimary)
                    .disabled(selected == nil)
                }
                HStack(spacing: 8) {
                    if item.kind == .review { Button("Coba lagi") { retry(item) }.buttonStyle(.sakuSmall) }
                    Button("Ubah & catat") { manual = item }.buttonStyle(.sakuSmall)
                }
            }
        }
    }

    private func confirm(_ item: PendingCapture, _ direction: Direction?, remember: Bool = true) {
        show(CaptureService(context: context).confirm(item, direction: direction, remember: remember))
    }

    private func directionTile(_ item: PendingCapture, _ direction: Direction, _ title: String, _ detail: String,
                               _ symbol: String, _ selected: Direction?) -> some View {
        let isOn = selected == direction
        return Button { choice[item.id] = direction } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(title, systemImage: symbol).font(.headline)
                        .foregroundStyle(direction == .income ? Theme.positive : .primary)
                    Spacer()
                    if isOn { Image(systemName: "checkmark").foregroundStyle(Theme.positive) }
                }
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(isOn ? Theme.positive.opacity(0.08) : Theme.surface2,
                        in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous)
                .strokeBorder(isOn ? Theme.positive : Theme.border, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Berguna setelah akun yang dibutuhkan ditambahkan.
    private func retry(_ item: PendingCapture) {
        let input = NotificationInput(provider: item.provider, title: item.title, subtitle: item.subtitle,
                                      body: item.body, postedAt: item.receivedAt)
        context.delete(item)
        try? context.save()
        show(CaptureService(context: context).capture(input))
    }

    private func show(_ outcome: CaptureService.Outcome) {
        switch outcome {
        case .recorded(let entry, _, _): message = "Tercatat \(entry.formatted(signed: true))"
        case .duplicate: message = "Sudah tercatat sebelumnya."
        case .ignored(let reason): message = reason.message
        case .waitingForPair: message = "Menunggu notifikasi pasangannya."
        case .needsReview(let reason): message = reason
        }
    }
}

/// Semua tagihan cicilan yang belum lunas, dikelompokkan per bulan.
struct BillsView: View {
    @Query(filter: #Predicate<Installment> { !$0.isPaid }, sort: \Installment.dueDate)
    private var open: [Installment]
    @State private var paying: Installment?

    var body: some View {
        let cal = Calendar.current
        let groups = Dictionary(grouping: open) { cal.dateInterval(of: .month, for: $0.dueDate)?.start ?? $0.dueDate }
            .sorted { $0.key < $1.key }
        List {
            ForEach(groups, id: \.key) { month, items in
                Section {
                    ForEach(items) { item in
                        Button { paying = item } label: {
                            BillRow(title: [item.account?.name, item.label].compactMap { $0 }.joined(separator: " · "),
                                    dueDate: item.dueDate, amount: Rupiah.format(item.amount),
                                    color: item.account?.provider.color ?? .gray)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    HStack {
                        Text(month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "id_ID"))))
                        Spacer()
                        Text(Rupiah.format(items.reduce(0) { $0 + $1.amount }))
                    }
                }
            }
        }
        .overlay { if open.isEmpty { ContentUnavailableView("Tidak ada tagihan", systemImage: "calendar") } }
        .navigationTitle("Tagihan")
        .sheet(item: $paying) { PayInstallmentView(installment: $0) }
    }
}

/// Panduan memasang automation Shortcuts + status per sumber (layar Figma "06 · Pencatat Otomatis").
struct ShortcutsGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \PendingCapture.receivedAt, order: .reverse) private var pending: [PendingCapture]
    @AppStorage(AutomationMonitor.key) private var automationRaw = Data()
    private var automationLog: AutomationLog { AutomationLog.decode(automationRaw) }

    private let steps = [
        "Buka app Shortcuts → tab Automation → tombol +.",
        "Pilih pemicu “Notification”, lalu pilih aplikasinya (mis. myBCA, GoPay). Jangan isi filter judul/isi dulu.",
        "Pilih “Run Immediately” dan matikan “Notify When Run”.",
        "Tambahkan action “Catat dari Notifikasi” milik Saku.",
        "Sumber: pilih sesuai aplikasinya.",
        "Isi Notifikasi → ketuk, pilih variabel Notification lalu properti “Body”/“Message”. Lakukan juga untuk Judul (Title), Subjudul (Subtitle), dan Tanggal (Date).",
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Panel {
                        Image(systemName: "bolt.fill")
                            .font(.title3).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
                        Text("Catat otomatis dari notifikasi").font(.title3.weight(.semibold))
                        Text("Setiap kali bank, e-wallet, atau PayLater mengirim notifikasi, Shortcuts meneruskannya ke Saku untuk dicatat.")
                            .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }

                    NavigationLink { AutomationTestView() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal")
                            Text("Uji automation").font(.subheadline.weight(.semibold))
                            Spacer()
                            AutomationStatusChip()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radiusM, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    sectionLabel("Contoh automation")
                    VStack(spacing: 8) {
                        automationBlock { Text("Saat menerima notifikasi dari"); Chip("myBCA") }
                        Image(systemName: "arrow.down").font(.subheadline).foregroundStyle(Theme.textSecondary)
                        automationBlock { Text("Catat dari Notifikasi"); Chip("Isi Notifikasi"); Text("dari"); Chip("BCA") }
                    }

                    sectionLabel("Langkah (ulangi untuk tiap aplikasi)")
                    Panel(spacing: 14) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { i, text in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(i + 1)").font(.subheadline.weight(.semibold))
                                    .frame(width: 26, height: 26)
                                    .background(Theme.accent.opacity(0.25), in: Circle())
                                Text(text).font(.subheadline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }

                    if !accounts.isEmpty {
                        sectionLabel("Status")
                        Panel {
                            ForEach(accounts) { account in
                                let last = [lastSeen(for: account), automationLog.lastRun(for: account.provider)?.date]
                                    .compactMap { $0 }.max()
                                HStack(spacing: 10) {
                                    Circle().fill(last == nil ? Theme.textSecondary : Theme.positive)
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(account.name).font(.subheadline.weight(.semibold))
                                        Text(last.map { "Automation terakhir jalan " + $0.relativeID }
                                             ?? "Automation belum pernah jalan")
                                            .font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    if last != nil {
                                        Image(systemName: "checkmark").font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.positive)
                                    }
                                }
                            }
                        }
                    }

                    if let profile = InstallExpiryReminders.profile {
                        sectionLabel("Masa pasang app")
                        Panel {
                            note("clock", "Masa pasang berakhir \(InstallExpiry.dateText(profile.expirationDate)).")
                            note("laptopcomputer.and.iphone", "Sebelum itu sambungkan iPhone ke Mac → Xcode → Run (▶) untuk memperpanjang 7 hari. Pengingat dikirim H-2, H-1 (09.00), dan 3 jam sebelum habis.")
                        }
                    }

                    sectionLabel("Penting")
                    Panel {
                        note("exclamationmark.triangle", "Selalu pilih variabel dari daftar, jangan mengetik teks “Notification” secara manual.")
                        note("calendar", "Isi Tanggal supaya dua transaksi yang sama persis tidak dianggap duplikat.")
                        note("lock.shield", "Kode OTP, transaksi gagal/pending, dan promo otomatis diabaikan dan tidak disimpan.")
                        note("wrench.and.screwdriver", "Automation tidak jalan? Pastikan “Run Immediately” aktif, buka Saku sekali setelah dipasang/diperbarui, lalu cek “Perlu Dicek” — notifikasi yang ragu-ragu masuk ke sana.")
                    }

                    sectionLabel("Tips")
                    Panel {
                        note("creditcard", "Pastikan akun untuk sumber itu sudah ditambahkan di Saku.")
                        note("book", "myBCA: aktifkan notifikasi “Financial Diary” di myBCA — formatnya (“You spent IDR …”) sudah dikenali.")
                        note("number", "Isi nomor rekening/VA (4 digit terakhir) di akun supaya transfer ke akun sendiri dikenali.")
                        note("tray", "Notifikasi yang tidak terbaca masuk ke “Perlu Dicek” — tidak ada yang hilang.")
                        note("arrow.left.arrow.right", "Top up e-wallet dari rekening otomatis dicatat sebagai transfer, bukan pengeluaran.")
                        note("mic", "Untuk transaksi tanpa notifikasi, pakai “Catat Cepat” lewat Siri: “Catat transaksi di Saku”.")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .background(Theme.bg)
            .navigationTitle("Pencatat Otomatis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Selesai") { dismiss() } } }
        }
    }

    /// Kapan terakhir notifikasi sumber ini diterima (tercatat atau masuk "Perlu dicek").
    private func lastSeen(for account: Account) -> Date? {
        let recorded = (account.entries ?? []).filter { $0.source == .notification }.map(\.date).max()
        let held = pending.first { $0.provider == account.provider }?.receivedAt
        return [recorded, held].compactMap { $0 }.max()
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased()).font(.footnote).foregroundStyle(Theme.textSecondary).padding(.top, 4)
    }

    private func note(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.subheadline).foregroundStyle(Theme.textSecondary).frame(width: 20)
            Text(text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func automationBlock<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        FlowRow(spacing: 6) { content() }
            .font(.subheadline)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Token variabel Shortcuts (chip ungu).
private struct Chip: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Theme.accent.opacity(0.22), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// Tata letak baris yang membungkus ke baris baru bila tidak muat.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(i)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

extension Date {
    /// "Hari ini, 08.15" / "Kemarin, 19.02" / "7 Des, 10.00"
    var reviewTime: String {
        let cal = Calendar.current
        let day = cal.isDateInToday(self) ? "Hari ini" : cal.isDateInYesterday(self) ? "Kemarin" : dayMonth
        return "\(day), \(clock)"
    }
}
