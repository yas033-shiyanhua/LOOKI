import Foundation

struct MediaFileStore {
    private let folderName = "JourneyMedia"

    var mediaDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(folderName, isDirectory: true)
    }

    func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
    }

    func save(_ sourceURL: URL, journeyID: UUID, captureID: UUID, preferredExtension: String? = nil) throws -> String {
        try ensureDirectory()
        let fileExtension = preferredExtension ?? sourceURL.pathExtension
        let safeExtension = fileExtension.isEmpty ? "dat" : fileExtension
        let fileName = "\(journeyID.uuidString)-\(captureID.uuidString).\(safeExtension)"
        let destinationURL = mediaDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: destinationURL)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        return fileName
    }

    func url(for fileName: String) -> URL {
        mediaDirectory.appendingPathComponent(fileName)
    }

    func delete(fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }
}
