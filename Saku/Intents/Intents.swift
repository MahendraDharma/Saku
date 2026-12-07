import AppIntents
import Foundation
import SakuCore

/// Daftar sumber untuk Shortcuts. AppIntents butuh daftar literal di sini,
/// jadi dibuat terpisah dari `Provider` tapi dengan rawValue yang sama.
enum SourceOption: String, AppEnum {
    case bca, mandiri, bri, bni, blu, jago, seabank, jenius
    case gopay, ovo, dana, shopeepay, linkaja
    case gopayLater, shopeePayLater, kredivo, akulaku
    case creditCard, cash, other

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sumber"

    static let caseDisplayRepresentations: [SourceOption: DisplayRepresentation] = [
        .bca: "BCA", .mandiri: "Mandiri", .bri: "BRI", .bni: "BNI", .blu: "blu",
        .jago: "Bank Jago", .seabank: "SeaBank", .jenius: "Jenius",
        .gopay: "GoPay", .ovo: "OVO", .dana: "DANA", .shopeepay: "ShopeePay", .linkaja: "LinkAja",
        .gopayLater: "GoPay Later", .shopeePayLater: "SPayLater", .kredivo: "Kredivo", .akulaku: "Akulaku",
        .creditCard: "Kartu Kredit", .cash: "Tunai", .other: "Lainnya",
    ]

    var provider: Provider { Provider(rawValue: rawValue) ?? .other }
}

/// Action yang dipasang di automation "Saat saya menerima notifikasi dari <aplikasi>".
/// Isi tiap parameter dengan PROPERTI variabel Notification (Title, Subtitle, Body/Message, Date) —
/// pilih dari daftar variabel, jangan diketik.
struct CaptureNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat dari Notifikasi"
    static let description = IntentDescription(
        "Membaca notifikasi bank, e-wallet, atau PayLater lalu mencatat transaksinya otomatis. Kode OTP tidak pernah disimpan.")
    static let openAppWhenRun = false

    @Parameter(title: "Sumber")
    var source: SourceOption

    @Parameter(title: "Isi Notifikasi")
    var text: String

    @Parameter(title: "Judul Notifikasi")
    var notificationTitle: String?

    @Parameter(title: "Subjudul Notifikasi")
    var notificationSubtitle: String?

    @Parameter(title: "Tanggal Notifikasi")
    var notificationDate: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Catat \(\.$text) dari \(\.$source)") {
            \.$notificationTitle
            \.$notificationSubtitle
            \.$notificationDate
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let service = CaptureService(context: AppModel.container.mainContext)
        let input = NotificationInput(provider: source.provider, title: notificationTitle,
                                      subtitle: notificationSubtitle, body: text, postedAt: notificationDate)
        let outcome = service.capture(input)
        AutomationMonitor.record(source.provider, outcome)
        switch outcome {
        case let .recorded(entry, transferMatched, installment):
            var message = "\(entry.direction == .income ? "Masuk" : "Keluar") \(entry.formatted())"
            if let merchant = entry.merchant { message += " · \(merchant)" }
            if transferMatched { message += " (transfer)" }
            if let installment { message += " — \(installment.label) lunas" }
            return .result(dialog: IntentDialog(stringLiteral: message))
        case .duplicate:
            return .result(dialog: "Sudah tercatat sebelumnya.")
        case let .ignored(reason):
            return .result(dialog: IntentDialog(stringLiteral: "Diabaikan: \(reason.message)"))
        case .waitingForPair:
            return .result(dialog: "Menunggu notifikasi pasangannya.")
        case let .needsReview(reason):
            return .result(dialog: IntentDialog(stringLiteral: "Perlu dicek: \(reason)"))
        }
    }
}

/// Catat cepat lewat Siri / Shortcuts, untuk transaksi yang tidak ada notifikasinya.
struct QuickLogIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat Cepat"
    static let description = IntentDescription("Mencatat pengeluaran atau pemasukan secara manual.")
    static let openAppWhenRun = false

    @Parameter(title: "Nominal (Rp)")
    var amount: Int

    @Parameter(title: "Sumber")
    var source: SourceOption

    @Parameter(title: "Pemasukan", default: false)
    var isIncome: Bool

    @Parameter(title: "Catatan")
    var note: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard amount > 0 else {
            return .result(dialog: "Nominal harus lebih dari 0.")
        }
        let context = AppModel.container.mainContext
        let accounts = (try? context.fetch(.init(sortBy: [SortDescriptor(\Account.sortOrder)]))) ?? []
        // Catat Cepat memakai akun Rupiah (nominal bulat).
        guard let account = accounts.first(where: { $0.provider == source.provider && !$0.isForeign }) else {
            return .result(dialog: IntentDialog(stringLiteral:
                "Belum ada akun \(source.provider.displayName). Tambahkan dulu di aplikasi."))
        }
        let direction: Direction = isIncome ? .income : .expense
        let category = Categorizer.category(merchant: note, text: note ?? "", direction: direction,
                                            isTopUp: false, isLiabilityAccount: account.isLiability)
        context.insert(LedgerEntry(amount: Int64(amount), direction: direction, category: category,
                                   note: note, source: .shortcut, account: account))
        try? context.save()
        return .result(dialog: IntentDialog(stringLiteral:
            "Tercatat \(Rupiah.format(Int64(amount))) di \(account.name)"))
    }
}

struct SakuShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: QuickLogIntent(),
            phrases: ["Catat transaksi di \(.applicationName)", "Catat pengeluaran \(.applicationName)"],
            shortTitle: "Catat Cepat",
            systemImageName: "plus.circle")
    }
}
