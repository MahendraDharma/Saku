import Foundation

/// "Bentuk" notifikasi: teks dengan nominal, angka, dan nama diganti penanda.
/// Dua notifikasi dengan format sama (beda nominal/penerima) menghasilkan bentuk yang sama.
///
/// Contoh: "Transfer Rp 5.000 ke MAHENDRA DHARMA PUTRA berhasil"
///       → "transfer <rp> ke <nama> berhasil"
///
/// Bentuk inilah yang diingat (dan kelak disinkron ke server) — bukan teks aslinya,
/// jadi nominal, nama, nomor rekening, dan OTP tidak ikut tersimpan.
public enum NotificationShape {
    public static func make(provider: Provider, title: String?, body: String) -> String {
        let parts = [title, body].compactMap { $0 }.map(skeleton).filter { !$0.isEmpty }
        return ([provider.rawValue] + parts).joined(separator: " | ")
    }

    static func skeleton(_ text: String) -> String {
        var s = " " + text.split(whereSeparator: \.isWhitespace).joined(separator: " ") + " "
        let rules: [(String, String)] = [
            // Nominal: "Rp 5.000", "Rp5.000,00", "IDR 200,360.00", "USD 12.50"
            (#"(?i)\b(?:rp\.?|idr|usd|sgd|eur|jpy|myr|aud)\s?[\d.,]*\d"#, "<rp>"),
            // Kata bersensor / berisi angka: "Mahe**ra", "XXXX3507", "#ST2612…"
            (#"\S*[*\d]\S*"#, "<x>"),
            // Rangkaian kata HURUF BESAR (≥2 huruf) = nama: "MAHENDRA DHARMA PUTRA", "FLIPTECH … PT"
            (#"\b[A-Z][A-Z&.'-]+(?:\s+[A-Z][A-Z&.'-]*)*\b"#, "<nama>"),
        ]
        for (pattern, token) in rules {
            s = s.replacingOccurrences(of: pattern, with: token, options: .regularExpression)
        }
        // Penanda berurutan digabung: "<x> <x> <x>" → "<x>"; "<nama> <x>" → "<nama>"
        s = s.replacingOccurrences(of: #"<(?:x|nama)>(?:\s+<(?:x|nama)>)+"#, with: "<nama>", options: .regularExpression)
        s = s.replacingOccurrences(of: "<x>", with: "<nama>")
        return s.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Kemiripan dua bentuk (0…1) — Jaccard atas kata, untuk variasi kecil (tanda baca, kata tambahan).
    static func similarity(_ a: String, _ b: String) -> Double {
        let ta = Set(a.split(whereSeparator: { $0.isWhitespace || $0 == "|" }))
        let tb = Set(b.split(whereSeparator: { $0.isWhitespace || $0 == "|" }))
        guard !ta.isEmpty || !tb.isEmpty else { return 1 }
        return Double(ta.intersection(tb).count) / Double(ta.union(tb).count)
    }
}

/// Jawaban "uang masuk / keluar" yang pernah diberikan pengguna, per bentuk notifikasi.
public struct LearnedPatterns: Codable, Equatable, Sendable {
    public struct Rule: Codable, Equatable, Sendable {
        public var shape: String
        public var direction: Direction
        /// Berapa kali pengguna menjawab begitu untuk bentuk ini.
        public var count: Int
        public var updatedAt: Date

        public init(shape: String, direction: Direction, count: Int = 1, updatedAt: Date = .now) {
            self.shape = shape
            self.direction = direction
            self.count = count
            self.updatedAt = updatedAt
        }
    }

    public static let limit = 300
    /// Bentuk yang tidak persis sama tetap dipakai bila kemiripannya setinggi ini.
    public static let similarityThreshold = 0.85
    /// Keyakinan hasil dari ingatan (di atas `CaptureService.minimumConfidence` = 0.6).
    public static let confidence = 0.85

    public private(set) var rules: [Rule]

    public init(rules: [Rule] = []) { self.rules = rules }

    /// Simpan jawaban pengguna. Jawaban terbaru menang bila berbeda dengan yang lama.
    public mutating func learn(shape: String, direction: Direction, at date: Date = .now) {
        if let i = rules.firstIndex(where: { $0.shape == shape }) {
            rules[i].count = rules[i].direction == direction ? rules[i].count + 1 : 1
            rules[i].direction = direction
            rules[i].updatedAt = date
        } else {
            rules.append(Rule(shape: shape, direction: direction, updatedAt: date))
        }
        if rules.count > Self.limit {
            rules.sort { $0.updatedAt > $1.updatedAt }
            rules.removeLast(rules.count - Self.limit)
        }
    }

    /// Pulihkan jawaban dari server (mis. setelah app dipasang ulang): hanya bentuk yang belum ada di HP,
    /// atau yang di server lebih baru. Jawaban di HP yang lebih baru tetap menang.
    public mutating func merge(_ remote: [Rule]) {
        for r in remote {
            if let i = rules.firstIndex(where: { $0.shape == r.shape }) {
                if r.updatedAt > rules[i].updatedAt { rules[i].direction = r.direction; rules[i].updatedAt = r.updatedAt }
            } else {
                rules.append(r)
            }
        }
        if rules.count > Self.limit {
            rules.sort { $0.updatedAt > $1.updatedAt }
            rules.removeLast(rules.count - Self.limit)
        }
    }

    public mutating func forget(shape: String) {
        rules.removeAll { $0.shape == shape }
    }

    /// Arah yang pernah dipilih untuk bentuk ini (atau bentuk yang sangat mirip, dari sumber yang sama).
    public func direction(for shape: String) -> Direction? {
        if let exact = rules.first(where: { $0.shape == shape }) { return exact.direction }
        let provider = shape.prefix { $0 != " " }
        let best = rules
            .filter { $0.shape.prefix { $0 != " " } == provider }
            .map { ($0, NotificationShape.similarity($0.shape, shape)) }
            .max { $0.1 < $1.1 }
        guard let best, best.1 >= Self.similarityThreshold else { return nil }
        return best.0.direction
    }

    /// Terapkan ingatan pada hasil parser yang belum yakin arahnya.
    public func apply(to parsed: ParsedNotification, shape: String, minimumConfidence: Double) -> ParsedNotification {
        guard parsed.confidence < minimumConfidence, let dir = direction(for: shape) else { return parsed }
        var p = parsed
        p.direction = dir
        p.confidence = Self.confidence
        p.template = "learned"
        return p
    }

    public static func decode(_ data: Data?) -> LearnedPatterns {
        guard let data, let v = try? JSONDecoder().decode(LearnedPatterns.self, from: data) else { return LearnedPatterns() }
        return v
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
}
