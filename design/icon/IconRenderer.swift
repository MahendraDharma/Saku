// Render ikon app Saku ke PNG 1024×1024.
// Pakai: swift design/icon/IconRenderer.swift <folder-output>
// Desain orisinal (bukan logo bank mana pun). Warna mengikuti token Theme (accent #5E5CE6).
import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

let accent = Color(hex: 0x5E5CE6)
let accentDeep = Color(hex: 0x2E2BA8)
let coin = Color(hex: 0xFFC83D)

/// Kantong celana: atas datar, sisi miring sedikit, bawah meruncing lembut.
struct Pocket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.04, y: r.minY + h * 0.70))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY),
                       control: CGPoint(x: r.maxX - w * 0.10, y: r.maxY - h * 0.05))
        p.addQuadCurve(to: CGPoint(x: r.minX + w * 0.04, y: r.minY + h * 0.70),
                       control: CGPoint(x: r.minX + w * 0.10, y: r.maxY - h * 0.05))
        p.closeSubpath()
        return p
    }
}

enum Variant { case light, dark, tinted }

/// Konsep A — "Kantong": saku berisi koin & kartu. Nama app = saku (kantong).
struct PocketIcon: View {
    var variant: Variant = .light
    var body: some View {
        ZStack {
            switch variant {
            case .light: LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom)
            case .dark: Color(hex: 0x0B0B12)
            case .tinted: Color.black
            }
            let pocketColor: Color = variant == .tinted ? .white : (variant == .dark ? accent : .white)
            ZStack(alignment: .top) {
                // Kartu yang menyembul
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(variant == .tinted ? Color(white: 0.55) : Color(hex: 0x30D158))
                    .frame(width: 330, height: 220)
                    .rotationEffect(.degrees(-12))
                    .offset(x: -70, y: -120)
                // Koin
                Circle()
                    .fill(variant == .tinted ? Color(white: 0.8) : coin)
                    .overlay(Circle().inset(by: 34).stroke(Color.black.opacity(0.12), lineWidth: 14))
                    .frame(width: 230, height: 230)
                    .offset(x: 95, y: -150)
                // Kantong
                Pocket()
                    .fill(pocketColor)
                    .frame(width: 560, height: 470)
                    .overlay(
                        Pocket()
                            .inset(by: 0)
                            .stroke(style: StrokeStyle(lineWidth: 12, lineCap: .round, dash: [26, 22]))
                            .foregroundStyle(variant == .light ? accent.opacity(0.45) : Color.black.opacity(0.25))
                            .padding(34)
                    )
                    .shadow(color: .black.opacity(variant == .light ? 0.25 : 0), radius: 24, y: 12)
            }
            .offset(y: 70)
        }
        .frame(width: 1024, height: 1024)
    }
}

extension Pocket: InsettableShape {
    func inset(by amount: CGFloat) -> some InsettableShape { self }
}

/// Konsep B — "Tumpukan kartu": tiga kartu bertumpuk seperti layar Home.
struct StackIcon: View {
    var body: some View {
        ZStack {
            Color(hex: 0x0B0B12)
            VStack(spacing: -250) {
                card(Color(hex: 0x17A9BD))
                card(Color(hex: 0x00805A))
                card(accent).overlay(alignment: .bottomLeading) {
                    Image(systemName: "bolt.fill").font(.system(size: 120, weight: .bold))
                        .foregroundStyle(.white).padding(48)
                }
            }
        }
        .frame(width: 1024, height: 1024)
    }
    func card(_ c: Color) -> some View {
        RoundedRectangle(cornerRadius: 56, style: .continuous)
            .fill(LinearGradient(colors: [c, c.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 700, height: 440)
            .shadow(color: .black.opacity(0.5), radius: 20, y: -6)
    }
}

/// Konsep C — "Koin S": huruf S tebal di dalam cincin koin.
struct CoinIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [accent, accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().stroke(.white.opacity(0.9), lineWidth: 44).frame(width: 640, height: 640)
            Text("S").font(.system(size: 520, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .offset(y: -10)
        }
        .frame(width: 1024, height: 1024)
    }
}


/// Konsep D — "Dompet": dompet lipat ungu dengan kancing koin emas.
struct WalletIcon: View {
    var body: some View {
        ZStack {
            Color(hex: 0x0B0B12)
            ZStack(alignment: .trailing) {
                // Kartu menyembul dari atas dompet
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color(hex: 0x30D158))
                    .frame(width: 520, height: 300)
                    .offset(x: -110, y: -150)
                RoundedRectangle(cornerRadius: 90, style: .continuous)
                    .fill(LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom))
                    .frame(width: 720, height: 500)
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
                // Tutup / tali dompet
                RoundedRectangle(cornerRadius: 70, style: .continuous)
                    .fill(Color.white.opacity(0.95))
                    .frame(width: 290, height: 190)
                    .overlay(alignment: .leading) {
                        Circle().fill(coin).frame(width: 110, height: 110).padding(.leading, 50)
                    }
                    .offset(x: 40)
            }
            .offset(y: 60)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// Konsep E — "Kantong Garis": versi minimal; garis kantong putih tebal + satu koin.
struct PocketLineIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [accent, accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(coin).frame(width: 220, height: 220).offset(y: -170)
            Pocket()
                .stroke(Color.white, style: StrokeStyle(lineWidth: 64, lineCap: .round, lineJoin: .round))
                .frame(width: 520, height: 440)
                .offset(y: 110)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// Konsep F — "Kantong Petir": kantong putih dengan petir = tercatat otomatis dari notifikasi.
struct PocketBoltIcon: View {
    var body: some View {
        ZStack {
            Color(hex: 0x0B0B12)
            Pocket()
                .fill(LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom))
                .frame(width: 640, height: 560)
                .overlay {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 300, weight: .bold))
                        .foregroundStyle(coin)
                        .offset(y: -20)
                }
                .offset(y: 40)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// Konsep G — "Tumpukan Koin": tiga tumpukan koin naik, seperti grafik tabungan.
struct CoinStackIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1C1C2E), Color(hex: 0x0B0B12)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: 40) {
                stack(2); stack(4); stack(6)
            }
            .offset(y: 60)
        }
        .frame(width: 1024, height: 1024)
    }
    func stack(_ n: Int) -> some View {
        VStack(spacing: -46) {
            ForEach(0..<n, id: \.self) { i in
                Capsule()
                    .fill(i == 0 ? Color(hex: 0x30D158) : coin)
                    .overlay(Capsule().stroke(Color.black.opacity(0.18), lineWidth: 8))
                    .frame(width: 220, height: 96)
            }
        }
    }
}

/// Konsep H — "Notifikasi Rp": gelembung notifikasi berisi Rp + titik badge.
struct NotifRpIcon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom)
            RoundedRectangle(cornerRadius: 120, style: .continuous)
                .fill(.white)
                .frame(width: 640, height: 520)
                .overlay {
                    Text("Rp").font(.system(size: 300, weight: .heavy, design: .rounded))
                        .foregroundStyle(accentDeep)
                }
                .overlay(alignment: .topTrailing) {
                    Circle().fill(Color(hex: 0x30D158))
                        .overlay(Circle().stroke(accent, lineWidth: 26))
                        .frame(width: 200, height: 200)
                        .offset(x: 60, y: -60)
                }
                .offset(y: 30)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// Lembar perbandingan: ikon dengan masker sudut iOS + label.
struct Sheet: View {
    let items: [(String, AnyView)]
    var body: some View {
        let cols = Array(repeating: GridItem(.fixed(300), spacing: 40), count: 4)
        VStack(alignment: .leading, spacing: 30) {
            Text("Pilihan logo Saku").font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(.white)
            LazyVGrid(columns: cols, spacing: 40) {
                ForEach(items.indices, id: \.self) { i in
                    VStack(spacing: 14) {
                        items[i].1
                            .frame(width: 1024, height: 1024)
                            .scaleEffect(260.0 / 1024.0)
                            .frame(width: 260, height: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 58, style: .continuous))
                        Text(items[i].0).font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(60)
        .background(Color(hex: 0x1C1C1E))
    }
}

@MainActor
func save<V: View>(_ view: V, _ path: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("render gagal: \(path)") }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("✓", path)
}

let out = CommandLine.arguments.dropFirst().first ?? "."
MainActor.assumeIsolated {
    save(PocketIcon(), out + "/A-kantong.png")
    save(StackIcon(), out + "/B-tumpukan-kartu.png")
    save(CoinIcon(), out + "/C-koin-s.png")
    save(PocketIcon(variant: .dark), out + "/A-kantong-dark.png")
    save(PocketIcon(variant: .tinted), out + "/A-kantong-tinted.png")
    save(WalletIcon(), out + "/D-dompet.png")
    save(PocketLineIcon(), out + "/E-kantong-garis.png")
    save(PocketBoltIcon(), out + "/F-kantong-petir.png")
    save(CoinStackIcon(), out + "/G-tumpukan-koin.png")
    save(NotifRpIcon(), out + "/H-notifikasi-rp.png")
    save(Sheet(items: [
        ("A · Kantong", AnyView(PocketIcon())),
        ("B · Tumpukan kartu", AnyView(StackIcon())),
        ("C · Koin S", AnyView(CoinIcon())),
        ("D · Dompet", AnyView(WalletIcon())),
        ("E · Kantong garis", AnyView(PocketLineIcon())),
        ("F · Kantong petir", AnyView(PocketBoltIcon())),
        ("G · Tumpukan koin", AnyView(CoinStackIcon())),
        ("H · Notifikasi Rp", AnyView(NotifRpIcon())),
    ]), out + "/pilihan-logo.png")
}
