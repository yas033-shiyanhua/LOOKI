import AVFoundation
import Foundation
import UIKit

struct ImageFileStore {
    private let folderName = "JourneyImages"

    var imageDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(folderName, isDirectory: true)
    }

    func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
    }

    func save(_ image: UIImage, journeyID: UUID, captureID: UUID) throws -> String {
        try ensureDirectory()
        let fileName = "\(journeyID.uuidString)-\(captureID.uuidString).jpg"
        let url = imageDirectory.appendingPathComponent(fileName)
        guard let data = image.normalizedUpOrientation().jpegData(compressionQuality: 0.92) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: [.atomic])
        return fileName
    }

    func url(for fileName: String) -> URL {
        imageDirectory.appendingPathComponent(fileName)
    }

    func image(for fileName: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: fileName).path)?.normalizedUpOrientation()
    }

    func delete(fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }
}

extension UIImage {
    func normalizedUpOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func videoThumbnail(from url: URL) -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true

        do {
            let cgImage = try generator.copyCGImage(at: .zero, actualTime: nil)
            return UIImage(cgImage: cgImage).normalizedUpOrientation()
        } catch {
            return nil
        }
    }
}
