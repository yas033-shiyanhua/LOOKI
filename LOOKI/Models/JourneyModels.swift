import CoreGraphics
import Foundation

enum JourneyKind: String, CaseIterable, Codable, Identifiable {
    case photo = "Photo"
    case video = "Video"
    case voice = "Voice"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .photo:
            "photo"
        case .video:
            "video"
        case .voice:
            "waveform"
        }
    }
}

enum JourneyTemplate: String, CaseIterable, Codable, Identifiable {
    case baby = "Baby"
    case fitness = "Fitness"
    case pet = "Pet"
    case couple = "Couple"
    case parents = "Parents"
    case house = "House"
    case coffee = "Coffee"
    case custom = "Custom"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .coffee:
            "Travel"
        default:
            rawValue
        }
    }

    var symbolName: String {
        switch self {
        case .baby: "figure.and.child.holdinghands"
        case .fitness: "figure.strengthtraining.traditional"
        case .pet: "pawprint"
        case .couple: "heart"
        case .parents: "person.2"
        case .house: "house"
        case .coffee: "airplane"
        case .custom: "square.and.pencil"
        }
    }
}

enum JourneyAspectRatio: String, CaseIterable, Codable, Identifiable {
    case square = "1:1"
    case fourThree = "4:3"
    case threeFour = "3:4"
    case sixteenNine = "16:9"
    case nineSixteen = "9:16"
    case fourFive = "4:5"
    case free = "Free"

    var id: String { rawValue }

    var value: CGFloat? {
        switch self {
        case .square: 1
        case .fourThree: 4.0 / 3.0
        case .threeFour: 3.0 / 4.0
        case .sixteenNine: 16.0 / 9.0
        case .nineSixteen: 9.0 / 16.0
        case .fourFive: 4.0 / 5.0
        case .free: nil
        }
    }
}

enum OverlayGuideType: String, CaseIterable, Codable, Identifiable {
    case fullBody = "Full Body"
    case halfBody = "Half Body"
    case head = "Head"

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)

        switch rawValue {
        case Self.fullBody.rawValue, "Rectangle", "Body", "Custom":
            self = .fullBody
        case Self.halfBody.rawValue:
            self = .halfBody
        case Self.head.rawValue, "Circle":
            self = .head
        default:
            self = .fullBody
        }
    }
}

struct NormalizedPoint: Codable, Hashable {
    var x: Double
    var y: Double

    static let center = NormalizedPoint(x: 0.5, y: 0.5)
}

struct NormalizedSize: Codable, Hashable {
    var width: Double
    var height: Double

    static let standard = NormalizedSize(width: 0.18, height: 0.25)
}

struct SecondaryGuideSettings: Identifiable, Codable, Hashable {
    var id: UUID
    var type: OverlayGuideType
    var opacity: Double
    var position: NormalizedPoint
    var size: NormalizedSize
    var rotation: Double

    init(
        id: UUID = UUID(),
        type: OverlayGuideType,
        opacity: Double = 0.35,
        position: NormalizedPoint,
        size: NormalizedSize,
        rotation: Double = 0
    ) {
        self.id = id
        self.type = type
        self.opacity = opacity
        self.position = position
        self.size = size
        self.rotation = rotation
    }

    var overlaySettings: OverlaySettings {
        OverlaySettings(
            type: type,
            opacity: opacity,
            position: position,
            size: size,
            rotation: rotation
        )
    }

    func updated(from settings: OverlaySettings) -> SecondaryGuideSettings {
        SecondaryGuideSettings(
            id: id,
            type: settings.type,
            opacity: settings.opacity,
            position: settings.position,
            size: settings.size,
            rotation: settings.rotation
        )
    }
}

struct OverlaySettings: Codable, Hashable {
    var type: OverlayGuideType
    var opacity: Double
    var position: NormalizedPoint
    var size: NormalizedSize
    var rotation: Double
    var secondaryGuides: [SecondaryGuideSettings]

    init(
        type: OverlayGuideType,
        opacity: Double,
        position: NormalizedPoint,
        size: NormalizedSize,
        rotation: Double,
        secondaryGuides: [SecondaryGuideSettings] = []
    ) {
        self.type = type
        self.opacity = opacity
        self.position = position
        self.size = size
        self.rotation = rotation
        self.secondaryGuides = secondaryGuides
    }

    enum CodingKeys: String, CodingKey {
        case type
        case opacity
        case position
        case size
        case rotation
        case secondaryGuides
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(OverlayGuideType.self, forKey: .type)
        opacity = try container.decode(Double.self, forKey: .opacity)
        position = try container.decode(NormalizedPoint.self, forKey: .position)
        size = try container.decode(NormalizedSize.self, forKey: .size)
        rotation = try container.decode(Double.self, forKey: .rotation)
        secondaryGuides = try container.decodeIfPresent([SecondaryGuideSettings].self, forKey: .secondaryGuides) ?? []
    }

    static let standard = OverlaySettings(
        type: .fullBody,
        opacity: 0.35,
        position: .center,
        size: .standard,
        rotation: 0
    )
}

enum ReminderCadence: String, CaseIterable, Codable, Identifiable {
    case everyDay = "Every day"
    case weekdays = "Weekdays"
    case weekends = "Weekends"
    case customDays = "Custom days"

    var id: String { rawValue }
}

struct ReminderSettings: Codable, Hashable {
    var isEnabled: Bool
    var cadence: ReminderCadence
    var customWeekdays: Set<Int>
    var hour: Int
    var minute: Int

    static let standard = ReminderSettings(
        isEnabled: false,
        cadence: .everyDay,
        customWeekdays: [2, 3, 4, 5, 6],
        hour: 9,
        minute: 0
    )
}

enum CaptureMediaKind: String, Codable, Hashable {
    case photo
    case video
    case voice
}

struct JourneyCapture: Identifiable, Codable, Hashable {
    var id: UUID
    var date: Date
    var imageFileName: String?
    var mediaFileName: String?
    var mediaKind: CaptureMediaKind?
    var originalSoundFileName: String?
    var isAnchor: Bool
    var note: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        imageFileName: String? = nil,
        mediaFileName: String? = nil,
        mediaKind: CaptureMediaKind? = nil,
        originalSoundFileName: String? = nil,
        isAnchor: Bool,
        note: String? = nil
    ) {
        self.id = id
        self.date = date
        self.imageFileName = imageFileName
        self.mediaFileName = mediaFileName
        self.mediaKind = mediaKind
        self.originalSoundFileName = originalSoundFileName
        self.isAnchor = isAnchor
        self.note = note
    }
}

struct Journey: Identifiable, Codable, Hashable {
    var id: UUID
    var kind: JourneyKind
    var name: String
    var template: JourneyTemplate
    var aspectRatio: JourneyAspectRatio
    var createdAt: Date
    var reminderSettings: ReminderSettings
    var overlaySettings: OverlaySettings
    var captures: [JourneyCapture]

    init(
        id: UUID = UUID(),
        kind: JourneyKind = .photo,
        name: String,
        template: JourneyTemplate,
        aspectRatio: JourneyAspectRatio,
        createdAt: Date = Date(),
        reminderSettings: ReminderSettings = .standard,
        overlaySettings: OverlaySettings = .standard,
        captures: [JourneyCapture] = []
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.template = template
        self.aspectRatio = aspectRatio
        self.createdAt = createdAt
        self.reminderSettings = reminderSettings
        self.overlaySettings = overlaySettings
        self.captures = captures
    }

    enum CodingKeys: String, CodingKey {
        case id
        case kind
        case name
        case template
        case aspectRatio
        case createdAt
        case reminderSettings
        case overlaySettings
        case captures
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decodeIfPresent(JourneyKind.self, forKey: .kind) ?? .photo
        name = try container.decode(String.self, forKey: .name)
        template = try container.decode(JourneyTemplate.self, forKey: .template)
        aspectRatio = try container.decode(JourneyAspectRatio.self, forKey: .aspectRatio)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        reminderSettings = try container.decode(ReminderSettings.self, forKey: .reminderSettings)
        overlaySettings = try container.decode(OverlaySettings.self, forKey: .overlaySettings)
        captures = try container.decode([JourneyCapture].self, forKey: .captures)
    }

    var anchorCapture: JourneyCapture? {
        captures.first(where: \.isAnchor)
    }

    var sortedCaptures: [JourneyCapture] {
        captures.sorted { $0.date < $1.date }
    }
}
