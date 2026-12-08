import Foundation
import SwiftData
import SakuCore

/// Inti fitur otomatis: menerima notifikasi dari Shortcuts, membacanya,
/// lalu mencatat transaksi (atau menaruhnya di kotak "Perlu dicek").
///
/// Urutan keputusan (lihat HANDOFF.md § Alur pencatatan):
/// 1. Parser: OTP/gagal/pending/promo → diabaikan, TIDAK disimpan sama sekali.
/// 2. Duplikat: teks+tanggal sama → abaikan; teks sama & waktu berdekatan → "kemungkinan duplikat".
/// 3. Potongan (GoPay merchant + Jago nominal) → tunggu pasangannya maks. 120 detik.
/// 4. Akun belum ada / keyakinan rendah → "Perlu dicek" (dengan hasil baca agar bisa dicatat 1 ketukan).
/// 5. Catat → pasangkan transfer → tandai cicilan PayLater lunas.
@MainActor
struct CaptureService {
    let context: ModelContext

    enum Outcome {
        case recorded(LedgerEntry, transferMatched: Bool, installmentPaid: Installment?)
        case duplicate
        case ignored(IgnoreReason)
        case waitingForPair
        case needsReview(String)
    }

    static let minimumConfidence = 0.6

    func capture(_ input: NotificationInput, receivedAt: Date = .now,
                 source: EntrySource = .notification) -> Outcome {
        let parsed = NotificationParser.parse(input)
        if case let .ignored(reason) = parsed { return .ignored(reason) }

        let date = input.postedAt ?? receivedAt
        let fullText = input.fullText
        let textFP = Fingerprint.make(provider: input.provider, text: fullText)
        let exactFP = Fingerprint.make(provider: input.provider, text: fullText, postedAt: input.postedAt)

        let recentEntries = fetchRecentEntries()
        let pending = (try? context.fetch(FetchDescriptor<PendingCapture>())) ?? []

        let existing = recentEntries.map { (exact: $0.fingerprint, text: $0.textFingerprint, date: $0.date) }
            + pending.map { (exact: Optional($0.fingerprint), text: $0.textFingerprint, date: $0.receivedAt) }
        let verdict = DuplicatePolicy.verdict(exactFingerprint: exactFP, textFingerprint: textFP, at: date,
                                              hasPostedDate: input.postedAt != nil, existing: existing)
        if verdict == .exactDuplicate { return .duplicate }

        @discardableResult
        func hold(_ reason: String, kind: PendingKind = .review, result: ParsedNotification? = nil,
                  fragment: PaymentFragment? = nil) -> PendingCapture {
            let item = PendingCapture(provider: input.provider, title: input.title, body: input.body,
                                      receivedAt: date, reason: reason, fingerprint: exactFP, kind: kind)
            item.subtitle = input.subtitle
            item.textFingerprint = textFP
            if let result {
                item.parsedAmount = result.amount
                item.parsedDirectionRaw = result.direction.rawValue
                item.parsedMerchant = result.merchant
                item.parsedCurrencyCode = result.currencyCode
            }
            if let fragment {
                item.pairKey = fragment.pairKey
                switch fragment.part {
                case let .amount(a): item.parsedAmount = a; item.parsedDirectionRaw = Direction.expense.rawValue
                case let .merchant(m): item.parsedMerchant = m; item.parsedDirectionRaw = Direction.expense.rawValue
                }
            }
            context.insert(item)
            try? context.save()
            return item
        }

        let accounts = (try? context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []

        // Potongan transaksi (GoPay + Jago).
        var result: ParsedNotification
        var recordProvider = input.provider
        switch parsed {
        case let .ignored(reason):
            return .ignored(reason)
        case let .unrecognized(why):
            hold(why)
            return .needsReview(why)
        case let .fragment(fragment):
            // Jago "You've paid … with GoPay" setelah GoPay "bayar … pake GoPay Tabungan by Jago"
            // = cermin dari transaksi yang sudah tercatat.
            if case let .amount(a) = fragment.part,
               recentEntries.contains(where: { $0.account?.provider == .gopay && $0.amount == a
                   && $0.direction == .expense && abs($0.date.timeIntervalSince(date)) <= FragmentPairing.window }) {
                return .ignored(.intermediate)
            }
            let waiting = pending.filter { $0.kind == .fragment }
            let candidates = waiting.compactMap { p in p.fragment.map { FragmentPairing.Pending(fragment: $0, receivedAt: p.receivedAt) } }
            let withFragment = waiting.filter { $0.fragment != nil }
            guard let paired = FragmentPairing.pair(fragment, at: date, with: candidates) else {
                hold("Menunggu notifikasi pasangannya (GoPay ↔ Jago). Jika tidak datang, catat manual.",
                     kind: .fragment, fragment: fragment)
                return .waitingForPair
            }
            context.delete(withFragment[paired.consumedIndex])
            // Transaksi dicatat di akun GoPay (sumber merchant).
            recordProvider = .gopay
            result = ParsedNotification(amount: paired.amount, direction: .expense, merchant: paired.merchant,
                                        confidence: 0.9, template: "gopay+jago")
        case let .transaction(t):
            // Format yang arahnya pernah dijawab pengguna di "Perlu dicek" → pakai jawaban itu.
            result = LearnedPatternStore.apply(to: t, provider: input.provider, title: input.title, body: input.body,
                                               minimumConfidence: Self.minimumConfidence)
        }

        if verdict == .possibleDuplicate {
            let reason = "Kemungkinan duplikat: teks sama persis dengan transaksi sebelumnya. Catat jika memang transaksi kedua."
            hold(reason, kind: .possibleDuplicate, result: result)
            return .needsReview(reason)
        }

        guard let account = Self.account(for: recordProvider, currency: result.currencyCode, in: accounts) else {
            let label = result.currencyCode == "IDR" ? recordProvider.displayName
                : "\(recordProvider.displayName) valas \(result.currencyCode)"
            let reason = "Belum ada akun \(label). Tambahkan akunnya, lalu coba lagi."
            hold(reason, result: result)
            return .needsReview(reason)
        }
        guard result.confidence >= Self.minimumConfidence else {
            let reason = "Belum yakin ini uang masuk atau keluar."
            hold(reason, result: result)
            return .needsReview(reason)
        }

        // Tanggal dari teks (Tokopedia Card "pada 05/12") lebih akurat daripada waktu notifikasi.
        let entryDate = result.dayMonth.flatMap { DateInference.resolve($0, reference: date) } ?? date
        let entry = record(result, on: account, date: entryDate, rawText: fullText, source: source, accounts: accounts)
        entry.fingerprint = exactFP
        entry.textFingerprint = textFP
        if let leg = result.exchangeLeg {
            recordExchangeLeg(leg, for: entry, on: account, accounts: accounts)
        }
        return finish(entry, account: account, text: fullText, accounts: accounts, recentEntries: recentEntries)
    }

    /// Akun untuk penyedia + mata uang. Akun IDR = akun tanpa mata uang khusus.
    static func account(for provider: Provider, currency: String, in accounts: [Account]) -> Account? {
        accounts.first { $0.provider == provider && $0.currencyCode == currency }
    }

    /// Notifikasi tukar valas menyebut Rupiah DAN valas → catat sisi valasnya di rekening valas
    /// (penyedia sama dulu, lalu akun mana pun dengan mata uang itu), lalu simpan kursnya.
    private func recordExchangeLeg(_ leg: ExchangeLeg, for entry: LedgerEntry, on account: Account,
                                   accounts: [Account]) {
        entry.category = .exchange
        guard let foreign = Self.account(for: account.provider, currency: leg.currencyCode, in: accounts)
                ?? accounts.first(where: { $0.currencyCode == leg.currencyCode }) else { return }
        let other = LedgerEntry(amount: leg.amount, direction: entry.direction == .expense ? .income : .expense,
                                category: .exchange, merchant: "Tukar dari \(account.currencyCode)",
                                date: entry.date, source: entry.source, account: foreign)
        let group = UUID()
        entry.transferGroupID = group
        other.transferGroupID = group
        context.insert(other)
        PaymentService.learnRate(rupiahSide: (account, entry.amount), foreignSide: (foreign, leg.amount),
                                 date: entry.date, context: context)
    }

    /// Kompatibilitas untuk pemanggil lama.
    func capture(provider: Provider, title: String?, body: String, at date: Date = .now,
                 source: EntrySource = .notification) -> Outcome {
        capture(NotificationInput(provider: provider, title: title, body: body), receivedAt: date, source: source)
    }

    /// Mencatat item "Perlu dicek" dengan hasil baca parser (atau arah yang dipilih pengguna).
    @discardableResult
    /// `remember`: simpan pilihan arah untuk notifikasi berformat sama (pilihan "Ingat format ini").
    func confirm(_ item: PendingCapture, direction: Direction? = nil, remember: Bool = true) -> Outcome {
        guard let amount = item.parsedAmount ?? AmountParser.firstAmount(in: item.fullText) else {
            return .needsReview("Nominal tidak ditemukan. Catat manual.")
        }
        let accounts = (try? context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        guard let account = Self.account(for: item.provider, currency: item.parsedCurrencyCode ?? "IDR", in: accounts)
                ?? accounts.first(where: { $0.provider == item.provider }) else {
            return .needsReview("Belum ada akun \(item.provider.displayName).")
        }
        let dir = direction ?? item.parsedDirection ?? .expense
        // Pengguna memilih arah sendiri → ingat untuk notifikasi berformat sama berikutnya.
        if item.kind == .review, remember, let direction {
            LearnedPatternStore.learn(provider: item.provider, title: item.title, body: item.body, direction: direction)
            Task { await PatternSync.sync() }
        }
        let merchant = item.parsedMerchant ?? NotificationParser.extractMerchant(from: item.body)
        let result = ParsedNotification(amount: amount, direction: dir, merchant: merchant, confidence: 1)
        let entry = record(result, on: account, date: item.receivedAt, rawText: item.fullText,
                           source: .notification, accounts: accounts)
        // Item kemungkinan-duplikat sengaja dicatat ulang → simpan sidik jari teks saja supaya tidak bentrok.
        entry.fingerprint = item.kind == .possibleDuplicate ? nil : item.fingerprint
        entry.textFingerprint = item.textFingerprint
        context.delete(item)
        return finish(entry, account: account, text: item.fullText, accounts: accounts,
                      recentEntries: fetchRecentEntries())
    }

    // MARK: - Langkah bersama

    private func record(_ result: ParsedNotification, on account: Account, date: Date, rawText: String,
                        source: EntrySource, accounts: [Account]) -> LedgerEntry {
        var category = Categorizer.category(merchant: result.merchant, text: rawText,
                                            direction: result.direction, isTopUp: result.isTopUp,
                                            isLiabilityAccount: account.isLiability)
        var merchant = result.merchant
        // Nomor tujuan milik akun sendiri (BRImo rekening tujuan / BRIVA top up) → transfer internal.
        if let number = result.counterpartyNumber,
           let own = accounts.first(where: { $0.id != account.id && $0.owns(number: number) }) {
            category = own.isLiability ? .debtPayment : (own.kind == .ewallet ? .topUp : .transfer)
            merchant = "Ke \(own.name)"
        }
        let entry = LedgerEntry(amount: result.amount, direction: result.direction, category: category,
                                merchant: merchant, date: date, source: source, account: account)
        entry.rawText = rawText
        entry.reference = result.reference
        context.insert(entry)
        return entry
    }

    private func finish(_ entry: LedgerEntry, account: Account, text: String, accounts: [Account],
                        recentEntries: [LedgerEntry]) -> Outcome {
        // Pasangkan dengan sisi lain transfer (misal top up BCA → GoPay).
        var matched = false
        let candidates = recentEntries.filter { $0.id != entry.id }.compactMap { $0.snapshot }
        if !entry.isTransfer, let snap = entry.snapshot,
           let match = TransferMatcher.match(for: snap, among: candidates),
           let other = recentEntries.first(where: { $0.id == match.id }) {
            let group = UUID()
            entry.transferGroupID = group
            other.transferGroupID = group
            if entry.category != .debtPayment { entry.category = .transfer }
            if other.category != .debtPayment { other.category = .transfer }
            matched = true
        }

        // Pembayaran cicilan PayLater dari rekening/e-wallet → tandai lunas otomatis.
        var paid: Installment?
        if !account.isLiability, !account.isForeign, entry.direction == .expense {
            paid = matchInstallmentPayment(entry: entry, text: text.lowercased(), accounts: accounts)
        }

        try? context.save()
        return .recorded(entry, transferMatched: matched, installmentPaid: paid)
    }

    /// Mencocokkan pembayaran dengan cicilan yang belum lunas: nominal sama,
    /// menyebut nama PayLater-nya, dan tanggalnya dekat jatuh tempo.
    private func matchInstallmentPayment(entry: LedgerEntry, text: String, accounts: [Account]) -> Installment? {
        for liability in accounts where liability.isLiability {
            guard liability.provider.mentionKeywords.contains(where: { text.contains($0) }) else { continue }
            let open = (liability.installments ?? [])
                .filter { !$0.isPaid && $0.amount == entry.amount }
                .filter { abs($0.dueDate.timeIntervalSince(entry.date)) < 20 * 86_400 }
                .sorted { $0.dueDate < $1.dueDate }
            if let installment = open.first {
                PaymentService(context: context).recordPayment(of: installment, existingEntry: entry)
                return installment
            }
        }
        return nil
    }

    private func fetchRecentEntries() -> [LedgerEntry] {
        var descriptor = FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 500
        return (try? context.fetch(descriptor)) ?? []
    }
}

extension LedgerEntry {
    var snapshot: TransactionSnapshot? {
        guard let accountID = account?.id else { return nil }
        return TransactionSnapshot(id: id, accountID: accountID, amount: amount,
                                   direction: direction, date: date, isTransfer: isTransfer,
                                   currencyCode: account?.currencyCode ?? "IDR")
    }
}
