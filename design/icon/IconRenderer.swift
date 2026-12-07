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
}
