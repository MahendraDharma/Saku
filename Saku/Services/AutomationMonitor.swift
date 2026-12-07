import Foundation
import SakuCore

/// Mencatat setiap kali automation Shortcuts menjalankan "Catat dari Notifikasi",
/// supaya app bisa menunjukkan automation mana yang hidup.
/// iOS tidak memberi tahu app automation apa saja yang dipasang — satu-satunya bukti adalah saat ia jalan.
/// Hanya ringkasan hasil yang disimpan, tidak pernah teks notifikasinya.
enum AutomationMonitor {
    static let key = "automationLog"
    /// Waktu mulai "Tes langsung" (detik sejak 1970); 0 = tidak sedang tes.
    static let testStartKey = "automationTestStart"

    static func load(_ defaults: UserDefaults = .standard) -> AutomationLog {
        AutomationLog.decode(defaults.data(forKey: key))
    }

    static func record(_ provider: Provider, _ outcome: CaptureService.Outcome, at date: Date = .now,
                       defaults: UserDefaults = .standard) {
        var log = load(defaults)
        log.append(run(provider, outcome, at: date))
        defaults.set(log.encoded(), forKey: key)
    }

    static func run(_ provider: Provider, _ outcome: CaptureService.Outcome, at date: Date) -> AutomationRun {
        switch outcome {
        case let .recorded(entry, transferMatched, installment):
            var summary = "\(entry.direction == .income ? "Masuk" : "Keluar") \(entry.formatted()) · \(entry.title)"
            if transferMatched { summary += " (transfer)" }
            if let installment { summary += " — \(installment.label) lunas" }
            return AutomationRun(provider: provider, date: date, result: .recorded, summary: summary)
        case .duplicate:
            return AutomationRun(provider: provider, date: date, result: .duplicate, summary: "Notifikasi yang sama sudah tercatat.")
        case let .ignored(reason):
            return AutomationRun(provider: provider, date: date, result: .ignored, summary: reason.message)
        case .waitingForPair:
            return AutomationRun(provider: provider, date: date, result: .waiting, summary: "Menunggu notifikasi pasangannya.")
        case let .needsReview(reason):
            return AutomationRun(provider: provider, date: date, result: .review, summary: reason)
        }
    }

    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
    }
}
