import Foundation
import UIKit

@MainActor
final class JourneyStore: ObservableObject {
    @Published private(set) var journeys: [Journey] = []
    @Published var lastError: String?

    private let imageStore = ImageFileStore()
    private let fileName = "journeys.json"

    private var storeURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(fileName)
    }

    init() {
        load()
    }

    func load() {
        do {
            guard FileManager.default.fileExists(atPath: storeURL.path) else {
                journeys = []
                return
            }
            let data = try Data(contentsOf: storeURL)
            journeys = try JSONDecoder.looki.decode([Journey].self, from: data)
        } catch {
            lastError = "LOOKI could not load saved journeys."
            journeys = []
        }
    }

    func createJourney(name: String, template: JourneyTemplate, aspectRatio: JourneyAspectRatio, anchorImage: UIImage, overlaySettings: OverlaySettings) throws -> Journey {
        let journeyID = UUID()
        let captureID = UUID()
        let imageFileName = try imageStore.save(anchorImage, journeyID: journeyID, captureID: captureID)
        let anchor = JourneyCapture(id: captureID, imageFileName: imageFileName, isAnchor: true)
        let journey = Journey(
            id: journeyID,
            kind: .photo,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            template: template,
            aspectRatio: aspectRatio,
            overlaySettings: overlaySettings,
            captures: [anchor]
        )
        journeys.insert(journey, at: 0)
        try save()
        return journey
    }

    func createJourney(name: String, kind: JourneyKind) throws -> Journey {
        let journey = Journey(
            kind: kind,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            template: .custom,
            aspectRatio: .threeFour
        )
        journeys.insert(journey, at: 0)
        try save()
        return journey
    }

    func addCapture(to journeyID: UUID, image: UIImage) throws {
        guard let index = journeys.firstIndex(where: { $0.id == journeyID }) else { return }
        let captureID = UUID()
        let fileName = try imageStore.save(image, journeyID: journeyID, captureID: captureID)
        journeys[index].captures.append(JourneyCapture(id: captureID, imageFileName: fileName, isAnchor: false))
        try save()
    }

    func replaceCapture(_ captureID: UUID, in journeyID: UUID, with image: UIImage) throws {
        guard let journeyIndex = journeys.firstIndex(where: { $0.id == journeyID }),
              let captureIndex = journeys[journeyIndex].captures.firstIndex(where: { $0.id == captureID }) else { return }
        let oldFile = journeys[journeyIndex].captures[captureIndex].imageFileName
        let fileName = try imageStore.save(image, journeyID: journeyID, captureID: captureID)
        if let oldFile {
            imageStore.delete(fileName: oldFile)
        }
        journeys[journeyIndex].captures[captureIndex].imageFileName = fileName
        journeys[journeyIndex].captures[captureIndex].date = Date()
        try save()
    }

    func deleteCapture(_ captureID: UUID, in journeyID: UUID) throws {
        guard let journeyIndex = journeys.firstIndex(where: { $0.id == journeyID }),
              let captureIndex = journeys[journeyIndex].captures.firstIndex(where: { $0.id == captureID }) else { return }
        let capture = journeys[journeyIndex].captures[captureIndex]
        journeys[journeyIndex].captures.remove(at: captureIndex)
        if let imageFileName = capture.imageFileName {
            imageStore.delete(fileName: imageFileName)
        }
        try save()
    }

    func updateJourney(name: String, template: JourneyTemplate, for journeyID: UUID) throws {
        guard let index = journeys.firstIndex(where: { $0.id == journeyID }) else { return }
        journeys[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        journeys[index].template = template
        try save()
    }

    func updateOverlay(_ overlay: OverlaySettings, for journeyID: UUID) throws {
        guard let index = journeys.firstIndex(where: { $0.id == journeyID }) else { return }
        journeys[index].overlaySettings = overlay
        try save()
    }

    func updateReminder(_ reminder: ReminderSettings, for journeyID: UUID) throws {
        guard let index = journeys.firstIndex(where: { $0.id == journeyID }) else { return }
        journeys[index].reminderSettings = reminder
        try save()
        ReminderScheduler().schedule(for: journeys[index])
    }

    func deleteJourney(_ journeyID: UUID) throws {
        guard let index = journeys.firstIndex(where: { $0.id == journeyID }) else { return }
        journeys[index].captures.compactMap(\.imageFileName).forEach { imageStore.delete(fileName: $0) }
        journeys.remove(at: index)
        ReminderScheduler().cancel(for: journeyID)
        try save()
    }

    func image(for capture: JourneyCapture) -> UIImage? {
        guard let imageFileName = capture.imageFileName else { return nil }
        return imageStore.image(for: imageFileName)
    }

    func imageURL(for capture: JourneyCapture) -> URL? {
        guard let imageFileName = capture.imageFileName else { return nil }
        return imageStore.url(for: imageFileName)
    }

    func journey(with id: UUID) -> Journey? {
        journeys.first(where: { $0.id == id })
    }

    private func save() throws {
        let data = try JSONEncoder.looki.encode(journeys)
        try data.write(to: storeURL, options: [.atomic])
    }
}

private extension JSONEncoder {
    static var looki: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var looki: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
