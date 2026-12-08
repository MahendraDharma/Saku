import SwiftUI
import SwiftData
import SakuCore

// MARK: - Indikator kecil di Home

/// "● Otomatis aktif" — hijau bila ada automation yang jalan dalam 7 hari terakhir.
struct AutomationStatusChip: View {
    @AppStorage(AutomationMonitor.key) private var raw = Data()

    var body: some View {
        let health = AutomationLog.decode(raw).health()
        HStack(spacing: 6) {
            Circle().fill(health.tint).frame(width: 8, height: 8)
            Text(health.shortText).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Theme.surface, in: Capsule())
        .foregroundStyle(health.tint == Theme.textSecondary ? Theme.textSecondary : .primary)
        .accessibilityLabel("Status pencatat otomatis: \(health.shortText)")
    }
}

extension AutomationHealth {
    var tint: Color {
        switch self {
        case .never: Theme.textSecondary
        case .active: Theme.positive
        case .quiet: Theme.warning
        }
    }

    var shortText: String {
        switch self {
        case .never: "Otomatis belum aktif"
        case .active: "Otomatis aktif"
        case .quiet: "Otomatis sepi"
        }
    }

    var detail: String {
        switch self {
        case .never: "Belum pernah jalan"
        case .active(let d), .quiet(let d): "Terakhir jalan \(d.relativeID)"
        }
    }
}

extension Date {
    /// "5 menit yang lalu"
    var relativeID: String {
        formatted(.relative(presentation: .named).locale(Locale(identifier: "id_ID")))
    }
}

// MARK: - Layar Uji Automation

struct AutomationTestView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @AppStorage(AutomationMonitor.key) private var raw = Data()
    @AppStorage(AutomationMonitor.testStartKey) private var testStart: Double = 0
    @AppStorage(LearnedPatternStore.key) private var learnedRaw = Data()
    @State private var testProvider: Provider?
    @State private var tick = Date.now

    // Uji teks
    @State private var dryProvider: Provider = .bca
    @State private var dryTitle = ""
    @State private var dryBody = ""
    @State private var dryResult: DryRun?
    @FocusState private var focused: Bool

    private var log: AutomationLog { AutomationLog.decode(raw) }

    /// Sumber yang punya akun + yang pernah menjalankan automation.
    private var providers: [Provider] {
        var list = accounts.map(\.provider).filter { $0 != .cash }
        for p in log.providers where !list.contains(p) { list.append(p) }
        var seen = Set<Provider>()
        return list.filter { seen.insert($0).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("iOS tidak memberi tahu app automation apa saja yang terpasang. Saku baru tahu automation hidup saat ia jalan — dari situ indikator di bawah dihitung.")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)

                sectionLabel("Tes langsung")
                liveTest

                sectionLabel("Status per sumber")
                statusPanel

                if !log.runs.isEmpty {
                    sectionLabel("Riwayat jalan")
                    historyPanel
                }

                sectionLabel("Uji teks notifikasi")
                dryRunPanel

                sectionLabel("Format yang diingat")
                learnedPanel
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg)
        .navigationTitle("Uji Automation")
        .navigationBarTitleDisplayMode(.large)
        // Muat ulang tiap 2 dtk selama tes (automation bisa jalan saat app di latar belakang).
        .task(id: testStart) {
            while testStart > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                reload()
            }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { reload() } }
    }

    private func reload() {
        raw = UserDefaults.standard.data(forKey: AutomationMonitor.key) ?? Data()
        tick = .now
    }

    // MARK: Tes langsung

    @ViewBuilder
    private var liveTest: some View {
        let start = Date(timeIntervalSince1970: testStart)
        let hit = testStart > 0 ? log.firstRun(after: start, provider: testProvider) : nil
        Panel(spacing: 12) {
            if testStart == 0 {
                Text("Tekan Mulai, lalu buat notifikasi dari app bank/e-wallet (mis. transaksi kecil atau transfer ke akun sendiri). Begitu automation memanggil Saku, hasilnya muncul di sini.")
                    .font(.subheadline)
                Picker("Sumber", selection: $testProvider) {
                    Text("Sumber apa saja").tag(Provider?.none)
                    ForEach(providers) { Text($0.displayName).tag(Provider?.some($0)) }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                Button("Mulai tes") { testStart = Date.now.timeIntervalSince1970 }
                    .buttonStyle(.sakuPrimary)
            } else if let hit {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Theme.positive)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automation BERHASIL jalan").font(.headline)
                        Text("\(hit.provider.displayName) · \(hit.date.clock)").font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                resultRow(hit)
                if hit.result == .review {
                    NavigationLink("Buka Perlu Dicek") { ReviewInboxView() }.buttonStyle(.sakuSecondary)
                }
                Button("Selesai") { testStart = 0 }.buttonStyle(.sakuSecondary)
            } else {
                HStack(spacing: 12) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Menunggu automation \(testProvider?.displayName ?? "")…").font(.headline)
                        Text("Mulai \(start.clock) · \(Int(tick.timeIntervalSince(start) / 60)) menit").font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Text("Boleh pindah ke app lain. Bila notifikasi sudah muncul tapi di sini tidak berubah setelah ±1 menit, automation tidak jalan: cek “Run Immediately”, aplikasi pemicu, dan action “Catat dari Notifikasi” di app Shortcuts.")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                Button("Batalkan tes", role: .cancel) { testStart = 0 }.buttonStyle(.sakuSecondary)
            }
        }
    }

    private func resultRow(_ run: AutomationRun) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(run.result.title).font(.subheadline.weight(.semibold))
                .foregroundStyle(run.result == .recorded ? Theme.positive
                                 : run.result == .review ? Theme.warning : .primary)
            Text(run.summary).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Status & riwayat

    private var statusPanel: some View {
        Panel {
            if providers.isEmpty {
                Text("Tambahkan akun dulu.").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            ForEach(Array(providers.enumerated()), id: \.element) { i, provider in
                if i > 0 { ThemeDivider() }
                let health = log.health(for: provider, now: tick)
                HStack(spacing: 10) {
                    Circle().fill(health.tint).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.displayName).font(.subheadline.weight(.semibold))
                        Text(health.detail + (log.lastRun(for: provider).map { " · \($0.result.title)" } ?? ""))
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Text(health.shortText.replacingOccurrences(of: "Otomatis ", with: ""))
                        .font(.caption.weight(.semibold)).foregroundStyle(health.tint)
                }
            }
            Text("Hijau = jalan dalam \(AutomationLog.quietAfterDays) hari terakhir. Oranye = sudah lama tidak jalan (automation mati, atau memang belum ada transaksi).")
                .font(.footnote).foregroundStyle(Theme.textSecondary)
        }
    }

    private var historyPanel: some View {
        Panel {
            ForEach(Array(log.runs.prefix(10).enumerated()), id: \.element.id) { i, run in
                if i > 0 { ThemeDivider() }
                HStack(alignment: .top, spacing: 10) {
                    Text(run.provider.displayName).font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    resultRow(run)
                    Text(run.date.reviewTime).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Button("Hapus riwayat", role: .destructive) { AutomationMonitor.clear(); reload() }
                .font(.footnote)
        }
    }

    // MARK: Format yang diingat

    private var syncStatus: String {
        guard PatternSync.isConfigured else { return "Sinkron server belum diatur — format hanya tersimpan di iPhone ini." }
        let d = UserDefaults.standard
        let shared = PatternSync.shared().rules.count
        if let err = d.string(forKey: PatternSync.lastErrorKey) { return "Sinkron gagal: \(err)" }
        let last = d.double(forKey: PatternSync.lastSyncKey)
        guard last > 0 else { return "Belum pernah sinkron dengan server." }
        return "Sinkron \(Date(timeIntervalSince1970: last).relativeID) · \(shared) format bersama dari pengguna lain"
    }

    private var learnedPanel: some View {
        let rules = LearnedPatterns.decode(learnedRaw).rules.sorted { $0.updatedAt > $1.updatedAt }
        return Panel {
            Text("Saat Anda memilih Pemasukan/Pengeluaran di Perlu Dicek, Saku mengingat format notifikasinya. Notifikasi berformat sama berikutnya langsung tercatat. Yang disimpan hanya formatnya — nominal, nama, dan angka diganti penanda.")
                .font(.footnote).foregroundStyle(Theme.textSecondary)
            if rules.isEmpty {
                Text("Belum ada format yang diingat.").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            Text(syncStatus).font(.caption).foregroundStyle(Theme.textSecondary)
            ForEach(rules, id: \.shape) { rule in
                ThemeDivider()
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: rule.direction == .income ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                        .foregroundStyle(rule.direction == .income ? Theme.positive : .white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.direction == .income ? "Uang masuk" : "Uang keluar").font(.subheadline.weight(.semibold))
                        Text(rule.shape).font(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        LearnedPatternStore.forget(shape: rule.shape)
                        Task { await PatternSync.sync() }
                        learnedRaw = UserDefaults.standard.data(forKey: LearnedPatternStore.key) ?? Data()
                    } label: { Image(systemName: "xmark.circle") }
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel("Lupakan format ini")
                }
            }
        }
    }

    // MARK: Uji teks (tanpa menyimpan)

    private var dryRunPanel: some View {
        Panel(spacing: 12) {
            Text("Tempel teks notifikasi untuk melihat cara Saku membacanya. Tidak ada yang disimpan.")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
            Picker("Sumber", selection: $dryProvider) {
                ForEach(Provider.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.menu).tint(.primary)
            TextField("Judul (opsional), mis. Financial Diary", text: $dryTitle)
                .focused($focused)
                .padding(12).background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
            TextField("Isi notifikasi", text: $dryBody, axis: .vertical)
                .lineLimit(3...6)
                .focused($focused)
                .padding(12).background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
            HStack(spacing: 8) {
                Button("Uji") {
                    focused = false
                    dryResult = DryRun.evaluate(provider: dryProvider, title: dryTitle, body: dryBody, accounts: accounts)
                }
                .buttonStyle(SakuButtonStyle(kind: .primary, compact: true))
                .disabled(dryBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Contoh myBCA") {
                    dryProvider = .bca
                    dryTitle = "Financial Diary"
                    dryBody = "You spent IDR 200,360.00 at Account Transfer."
                    dryResult = nil
                }
                .buttonStyle(.sakuSmall)
            }
            if let dryResult {
                VStack(alignment: .leading, spacing: 6) {
                    Label(dryResult.verdict, systemImage: dryResult.symbol)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(dryResult.tint)
                    ForEach(dryResult.rows, id: \.0) { label, value in
                        StatRow(label: label, value: value)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.radiusS, style: .continuous))
            }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased()).font(.footnote).foregroundStyle(Theme.textSecondary).padding(.top, 4)
    }
}

/// Hasil "Uji teks": apa yang akan terjadi bila notifikasi ini masuk lewat automation.
struct DryRun {
    var verdict: String
    var symbol: String
    var tint: Color
    var rows: [(String, String)] = []

    @MainActor
    static func evaluate(provider: Provider, title: String, body: String, accounts: [Account]) -> DryRun {
        let input = NotificationInput(provider: provider, title: title.isEmpty ? nil : title, body: body)
        switch NotificationParser.parse(input) {
        case let .ignored(reason):
            return DryRun(verdict: "Diabaikan", symbol: "nosign", tint: Theme.textSecondary,
                          rows: [("Alasan", reason.message)])
        case let .unrecognized(why):
            return DryRun(verdict: "Masuk Perlu Dicek", symbol: "tray", tint: Theme.warning, rows: [("Alasan", why)])
        case .fragment:
            return DryRun(verdict: "Menunggu notifikasi pasangannya", symbol: "link", tint: Theme.warning,
                          rows: [("Info", "Potongan transaksi GoPay ↔ Jago")])
        case let .transaction(parsed):
            let p = LearnedPatternStore.apply(to: parsed, provider: provider, title: input.title, body: body,
                                              minimumConfidence: CaptureService.minimumConfidence)
            let currency = Currency.find(p.currencyCode)
            let category = Categorizer.category(merchant: p.merchant, text: input.fullText, direction: p.direction,
                                                isTopUp: p.isTopUp)
            var rows: [(String, String)] = [
                ("Nominal", currency.format(p.amount)),
                ("Arah", p.direction == .income ? "Uang masuk" : "Uang keluar"),
                ("Merchant", p.merchant ?? "—"),
                ("Kategori", category.displayName),
                ("Keyakinan", "\(Int((p.confidence * 100).rounded()))%"),
                ("Template", p.template),
            ]
            if CaptureService.account(for: provider, currency: p.currencyCode, in: accounts) == nil {
                rows.insert(("Akun", "Belum ada akun \(provider.displayName)"), at: 0)
                return DryRun(verdict: "Masuk Perlu Dicek — tambahkan akun dulu", symbol: "tray", tint: Theme.warning, rows: rows)
            }
            if p.confidence < CaptureService.minimumConfidence {
                return DryRun(verdict: "Masuk Perlu Dicek — belum yakin arahnya", symbol: "tray", tint: Theme.warning, rows: rows)
            }
            return DryRun(verdict: "Akan tercatat otomatis", symbol: "checkmark.circle.fill", tint: Theme.positive, rows: rows)
        }
    }
}
