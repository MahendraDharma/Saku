import Foundation
import SakuCore

/// Sinkron "format yang diingat" dengan server Saku (victus, lewat Tailscale Funnel).
///
/// - Yang dikirim hanya bentuk bersensor + arah (lihat `NotificationShape`) dan id perangkat acak.
/// - Pencatatan tidak pernah menunggu server: automation memakai salinan lokal.
/// - Dari server: jawaban perangkat ini (pulih setelah pasang ulang) + format yang disepakati banyak perangkat.
/// - URL & kunci di `ServerSecrets.swift` (tidak di-commit). Kosong = sinkron mati.
enum PatternSync {
    static let sharedKey = "sharedPatterns"
    static let deviceKey = "syncDeviceID"
    static let lastSyncKey = "patternLastSync"
    static let lastErrorKey = "patternSyncError"
    /// Format yang dihapus pengguna, menunggu dihapus juga di server.
    static let forgetKey = "patternPendingForget"

    static func markForgotten(_ shape: String, _ d: UserDefaults = .standard) {
        var list = d.stringArray(forKey: forgetKey) ?? []
        if !list.contains(shape) { list.append(shape) }
        d.set(list, forKey: forgetKey)
    }

    static var isConfigured: Bool { !ServerSecrets.baseURL.isEmpty && !ServerSecrets.apiKey.isEmpty }

    static func deviceID(_ d: UserDefaults = .standard) -> String {
        if let id = d.string(forKey: deviceKey) { return id }
        let id = UUID().uuidString
        d.set(id, forKey: deviceKey)
        return id
    }

    static func shared(_ d: UserDefaults = .standard) -> LearnedPatterns {
        LearnedPatterns.decode(d.data(forKey: sharedKey))
    }

    private struct Vote: Codable { var shape: String; var direction: Direction }
    private struct VotesBody: Codable { var device: String; var votes: [Vote] }
    private struct ForgetBody: Codable { var device: String; var shapes: [String] }
    private struct RemoteRule: Codable { var shape: String; var direction: Direction; var updatedAt: Double }
    private struct PatternsResponse: Codable { var patterns: [RemoteRule] }

    private static var running = false

    /// Kirim jawaban lokal, pulihkan yang hilang, ambil format bersama. Aman dipanggil berkali-kali.
    @MainActor
    static func sync(_ d: UserDefaults = .standard) async {
        guard isConfigured, !running else { return }
        running = true
        defer { running = false }
        let device = deviceID(d)
        do {
            if let forgotten = d.stringArray(forKey: forgetKey), !forgotten.isEmpty {
                _ = try await request("POST", "/v1/forget",
                                      body: try JSONEncoder().encode(ForgetBody(device: device, shapes: forgotten)))
                d.removeObject(forKey: forgetKey)
            }
            let local = LearnedPatternStore.load(d)
            if !local.rules.isEmpty {
                let body = VotesBody(device: device,
                                     votes: local.rules.map { Vote(shape: $0.shape, direction: $0.direction) })
                _ = try await request("POST", "/v1/votes", body: try JSONEncoder().encode(body))
            }
            let mine = try JSONDecoder().decode(PatternsResponse.self,
                                                from: try await request("GET", "/v1/mine?device=\(device)"))
            var merged = LearnedPatternStore.load(d)
            merged.merge(mine.patterns.map {
                .init(shape: $0.shape, direction: $0.direction, updatedAt: Date(timeIntervalSince1970: $0.updatedAt))
            })
            LearnedPatternStore.save(merged, d)

            let common = try JSONDecoder().decode(PatternsResponse.self,
                                                  from: try await request("GET", "/v1/patterns"))
            let shared = LearnedPatterns(rules: common.patterns.map {
                .init(shape: $0.shape, direction: $0.direction, updatedAt: Date(timeIntervalSince1970: $0.updatedAt))
            })
            d.set(shared.encoded(), forKey: sharedKey)
            d.set(Date.now.timeIntervalSince1970, forKey: lastSyncKey)
            d.removeObject(forKey: lastErrorKey)
        } catch {
            d.set(error.localizedDescription, forKey: lastErrorKey)
        }
    }

    private static func request(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        guard let url = URL(string: ServerSecrets.baseURL + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("Bearer \(ServerSecrets.apiKey)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
