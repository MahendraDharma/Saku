import Foundation
import SakuCore

/// Ingatan "uang masuk/keluar" per bentuk notifikasi (lihat `LearnedPatterns` di SakuCore).
/// Hanya bentuk (nominal/nama/angka diganti penanda) yang disimpan — tidak pernah teks aslinya.
enum LearnedPatternStore {
    static let key = "learnedPatterns"

    static func load(_ defaults: UserDefaults = .standard) -> LearnedPatterns {
        LearnedPatterns.decode(defaults.data(forKey: key))
    }

    static func save(_ patterns: LearnedPatterns, _ defaults: UserDefaults = .standard) {
        defaults.set(patterns.encoded(), forKey: key)
    }

    static func shape(provider: Provider, title: String?, body: String) -> String {
        NotificationShape.make(provider: provider, title: title, body: body)
    }

    static func learn(provider: Provider, title: String?, body: String, direction: Direction,
                      defaults: UserDefaults = .standard) {
        var patterns = load(defaults)
        patterns.learn(shape: shape(provider: provider, title: title, body: body), direction: direction)
        save(patterns, defaults)
    }

    /// Jawaban pengguna sendiri dulu; bila tidak ada, format yang disepakati banyak perangkat (server).
    static func apply(to parsed: ParsedNotification, provider: Provider, title: String?, body: String,
                      minimumConfidence: Double) -> ParsedNotification {
        let shape = shape(provider: provider, title: title, body: body)
        let own = load().apply(to: parsed, shape: shape, minimumConfidence: minimumConfidence)
        if own.template == "learned" { return own }
        var shared = PatternSync.shared().apply(to: parsed, shape: shape, minimumConfidence: minimumConfidence)
        if shared.template == "learned" { shared.template = "learned.shared" }
        return shared
    }

    static func forget(shape: String, defaults: UserDefaults = .standard) {
        var patterns = load(defaults)
        patterns.forget(shape: shape)
        save(patterns, defaults)
        PatternSync.markForgotten(shape, defaults)
    }
}
