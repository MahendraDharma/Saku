import SwiftUI
import PhotosUI
import UIKit

/// Gambar desain kartu pilihan pengguna (seperti Worthful menampilkan kartu asli).
/// Saku sendiri tidak membawa logo/desain kartu bank; pengguna memilih gambar dari Foto
/// (mis. foto kartunya sendiri atau gambar kartu dari situs/app bank), lalu kita potong ke rasio kartu.
enum CardArt {
    /// Rasio kartu ISO/IEC 7810 ID-1: 85,6 × 54 mm.
    static let aspectRatio: CGFloat = 85.6 / 54

    /// Potong tengah ke rasio kartu, kecilkan ke lebar 1200 px, simpan JPEG.
    static func prepare(_ data: Data) -> Data? {
        guard let source = UIImage(data: data)?.normalizedOrientation(), let cg = source.cgImage else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        var crop = CGRect(x: 0, y: 0, width: w, height: h)
        if w / h > aspectRatio {
            crop.size.width = h * aspectRatio
            crop.origin.x = (w - crop.width) / 2
        } else {
            crop.size.height = w / aspectRatio
            crop.origin.y = (h - crop.height) / 2
        }
        guard let cropped = cg.cropping(to: crop.integral) else { return nil }
        let targetWidth = min(1200, crop.width)
        let size = CGSize(width: targetWidth, height: (targetWidth / aspectRatio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }

    static let footnote = "Pakai gambar desain kartu Anda sendiri, mis. foto kartu atau gambar kartu dari app/situs bank. Gambar dipotong ke bentuk kartu dan hanya disimpan di HP ini. Hindari foto yang memperlihatkan nomor kartu lengkap atau CVV."

    private static let cache = NSCache<NSString, UIImage>()

    /// Decode sekali per akun + isi data.
    static func image(for account: Account) -> UIImage? {
        guard let data = account.cardImageData else { return nil }
        let key = "\(account.id.uuidString)-\(data.count)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

private extension UIImage {
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        return UIGraphicsImageRenderer(size: size).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}

/// Tombol "Pilih gambar kartu" + pratinjau; dipakai di Tambah Akun dan Detail.
struct CardArtPicker: View {
    @Binding var imageData: Data?
    @State private var item: PhotosPickerItem?
    @State private var loading = false

    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            Label(imageData == nil ? "Pilih gambar kartu" : "Ganti gambar kartu", systemImage: "photo.on.rectangle")
        }
        .onChange(of: item) {
            guard let item else { return }
            loading = true
            Task {
                let raw = try? await item.loadTransferable(type: Data.self)
                let prepared = await Task.detached { raw.flatMap(CardArt.prepare) }.value
                await MainActor.run {
                    if let prepared { imageData = prepared }
                    loading = false
                    self.item = nil
                }
            }
        }
        if loading { ProgressView() }
        if let data = imageData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(CardArt.aspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button("Pakai tampilan standar", role: .destructive) { imageData = nil }
        }
    }
}
