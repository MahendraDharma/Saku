import Foundation

/// Template untuk format notifikasi asli per aplikasi.
///
/// Pola GoPay, Jago, BRImo, QRIS, dan Tokopedia Card diadaptasi dari proyek KAYA
/// (github.com/abidazizi12/kaya, lisensi MIT) — lihat THIRD_PARTY_NOTICES.md.
/// Template dicoba berurutan; yang pertama cocok dipakai. Jika tidak ada yang cocok,
/// parser generik yang bekerja.
enum Templates {

    static func match(_ input: NotificationInput) -> ParseOutcome? {
        let body = input.flatBody
        let all = input.fullText.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let p = input.provider

        // Jago: "You've paid Rp37.000 with GoPay" → nominal tanpa merchant.
        if p == .jago || p == .gopay,
           let g = captures(#"you'?ve\s+paid\s+Rp\.?\s?([\d.]+(?:,\d+)?)\s+with\s+GoPay"#, in: all),
           let amount = AmountParser.parseNumber(g[0]) {
            return .fragment(PaymentFragment(part: .amount(amount), pairKey: "gopay-jago"))
        }
        if p == .jago, captures(#"you'?ve\s+received"#, in: all) != nil {
            return .ignored(.intermediate)
        }

        if p == .gopay {
            // GoPay: "Kamu berhasil membayar transaksimu di X" → merchant tanpa nominal.
            if !containsRupiah(body),
               let g = captures(#"berhasil\s+membayar\s+transaksimu\s+di\s+(.+?)(?:\s+-\s+gopay)?\s*[!.]?$"#, in: body) {
                return .fragment(PaymentFragment(part: .merchant(g[0].trimmingCharacters(in: .whitespaces)),
                                                 pairKey: "gopay-jago"))
            }
            // GoPay: "...bayar Rp12.000 ke X." / "...bayar Rp37.000 ke X pake GoPay Tabungan by Jago."
            if let g = captures(#"bayar\s+Rp\.?\s?([\d.]+(?:,\d+)?)\s+ke\s+(.+?)(?:\s+pake\s+.+?)?\.?$"#, in: body),
               let amount = AmountParser.parseNumber(g[0]) {
                return .transaction(ParsedNotification(amount: amount, direction: .expense, merchant: g[1],
                                                       confidence: 0.95, template: "gopay.bayar"))
            }
            if captures(#"gopay\s+coins"#, in: all) != nil, captures(#"bayar"#, in: all) == nil {
                return .ignored(.promo)
            }
        }

        // myBCA "Financial Diary" (contoh asli 2026-12-08):
        // "You spent IDR 200,360.00 at Account Transfer." → pengeluaran.
        // Varian masuk diduga "You received IDR … from …" (belum ada contoh asli).
        if p == .bca {
            if let g = captures(#"you\s+spent\s+(?:IDR|Rp\.?)\s?([\d.,]+?)\s+(?:at|on|for)\s+(.+?)\.?$"#, in: all),
               let amount = AmountParser.parseNumber(g[0]), amount > 0 {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .expense, merchant: bcaDiaryMerchant(g[1]),
                    confidence: 0.95, template: "mybca.diary.spent"))
            }
            // "You received IDR 5,000.00 from Mahe**ra ***rma *u at Account Transfer category." (asli)
            if let g = captures(#"you\s+(?:received|earned|got)\s+(?:IDR|Rp\.?)\s?([\d.,]+?)\s+from\s+(.+?)\s+at\s+(.+?)\.?$"#, in: all),
               let amount = AmountParser.parseNumber(g[0]), amount > 0 {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .income, merchant: g[1].trimmingCharacters(in: .whitespaces),
                    confidence: 0.9, template: "mybca.diary.received"))
            }
            if let g = captures(#"you\s+(?:received|earned|got)\s+(?:IDR|Rp\.?)\s?([\d.,]+?)\s+(?:from|at)\s+(.+?)\.?$"#, in: all),
               let amount = AmountParser.parseNumber(g[0]), amount > 0 {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .income, merchant: bcaDiaryMerchant(g[1]),
                    confidence: 0.9, template: "mybca.diary.received"))
            }
        }

        // blu (contoh asli 2026-12-08):
        // "Kamu Berhasil Mengirimkan Dana!" / "Transfer Rp 5.000 ke MAHENDRA DHARMA PUTRA berhasil" → keluar.
        // "Kamu Menerima Dana Nih!" / "Hore! Ada dana masuk Rp 200.000 dari X" → masuk (parser generik sudah benar).
        if p == .blu,
           let g = captures(#"transfer\s+Rp\.?\s?([\d.]+(?:,\d+)?)\s+ke\s+(.+?)\s+berhasil"#, in: all),
           let amount = AmountParser.parseNumber(g[0]), amount > 0 {
            return .transaction(ParsedNotification(amount: amount, direction: .expense, merchant: g[1],
                                                   confidence: 0.95, template: "blu.kirim"))
        }

        if p == .bri {
            let succeeded = captures(#"berhasil"#, in: body) != nil
            let amount = AmountParser.classifiedAmounts(in: body).first { !$0.isBalance }?.value
            // BRImo: "Transfer dari XXXX3507 dengan nomor rekening tujuan XXXX0509 sebesar Rp31.000,00 BERHASIL"
            if succeeded, let amount,
               let g = captures(#"Transfer\s+dari\s+\S+\s+dengan\s+nomor\s+rekening\s+tujuan\s+(\S+)"#, in: body) {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .expense, merchant: "Transfer ke …\(g[0].suffix(4))",
                    confidence: 0.95, counterpartyNumber: g[0], template: "brimo.transfer"))
            }
            // BRImo: pembayaran BRIVA (virtual account) — bisa top-up e-wallet milik sendiri.
            if succeeded, let amount, let g = captures(#"BRIVA\s+(\d{8,})"#, in: body) {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .expense, merchant: "BRIVA \(g[0])",
                    confidence: 0.9, counterpartyNumber: g[0], template: "brimo.briva"))
            }
            if succeeded, let amount, captures(#"pembelian\s+QRIS"#, in: body) != nil {
                return .transaction(ParsedNotification(
                    amount: amount, direction: .expense,
                    merchant: NotificationParser.extractMerchant(from: body) ?? "Belanja QRIS",
                    confidence: 0.9, template: "brimo.qris"))
            }
        }

        // Tokopedia Card: "...transaksi pakai Tokopedia Card ... senilai Rp150.000 di X pada 05/12"
        if p == .creditCard || p == .other,
           let g = captures(#"transaksi\s+pakai\s+Tokopedia\s+Card.*?senilai\s+Rp\.?\s?([\d.]+(?:,\d+)?)\s+di\s+(.+?)\s+pada\s+(\d{1,2})\/(\d{1,2})"#, in: body),
           let amount = AmountParser.parseNumber(g[0]), let d = Int(g[2]), let m = Int(g[3]) {
            return .transaction(ParsedNotification(
                amount: amount, direction: .expense, merchant: g[1], confidence: 0.95,
                dayMonth: DayMonth(day: d, month: m), template: "tokopediaCard"))
        }

        // E-wallet menerima pembayaran QRIS: "QRIS diterima ..." / "Rp50.000 di X"
        if p.kind == .ewallet,
           captures(#"qris.*dite"#, in: all) != nil || ((input.title ?? "").isEmpty && captures(#"^Rp\.?\s?[\d.,]+\s+di\s+\S"#, in: body) != nil),
           let amount = AmountParser.classifiedAmounts(in: body).first(where: { !$0.isBalance })?.value {
            let who = captures(#"\sdi\s+(.+?)\.?$"#, in: body)?.first
            return .transaction(ParsedNotification(
                amount: amount, direction: .income, merchant: who.map { "QRIS: \($0)" } ?? "QRIS diterima",
                confidence: 0.85, template: "qris.received"))
        }
        return nil
    }

    // MARK: - Helper regex

    /// Grup tangkapan pertama yang cocok (case-insensitive), atau nil.
    /// Jika pola tidak punya grup, mengembalikan array kosong saat cocok.
    static func captures(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, range: range) else { return nil }
        return (1..<max(1, m.numberOfRanges)).compactMap { i in
            guard i < m.numberOfRanges, let r = Range(m.range(at: i), in: text) else { return nil }
            return String(text[r])
        }
    }

    /// Financial Diary memakai label kategori berbahasa Inggris, bukan nama toko.
    /// myBCA Financial Diary menyebut kategori, bukan selalu merchant:
    /// "at Account Transfer", "at Miscellaneous category" (contoh asli 2026-12-08).
    static func bcaDiaryMerchant(_ raw: String) -> String? {
        var name = raw.trimmingCharacters(in: .whitespaces)
        if let r = name.range(of: #"\s+category$"#, options: [.regularExpression, .caseInsensitive]) {
            name.removeSubrange(r)
        }
        switch name.lowercased() {
        case "account transfer": return "Transfer keluar"
        case "incoming transfer": return "Transfer masuk"
        case "miscellaneous", "others", "other", "uncategorized", "": return nil
        default: return name
        }
    }

    static func containsRupiah(_ text: String) -> Bool {
        captures(#"(?:Rp\.?|IDR)\s?\d"#, in: text) != nil
    }
}
